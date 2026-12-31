# frozen_string_literal: true

require "digest"
require_relative "artifact_store"

module Metanorma
  class Collection
    # The complete set of inputs that determine a document's compiled
    # output, as one content-addressed digest (metanorma#2140).
    #
    # Starting from a source file the closure follows:
    #
    # * every AsciiDoc +include::+ target, transitively -- literal paths,
    #   glob patterns (the metanorma GlobIncludeProcessor) and targets built
    #   from document attributes the scanned files define;
    # * every +embed::+ target, transitively;
    # * every update-records register (+:update-records:+ document attribute
    #   and +update-records=+ on a block), resolved against the member's
    #   folder like standoc;
    # * every local asset the sources reference (+image::+, +image:+,
    #   +audio::+, +video::+), honouring +:imagesdir:+;
    # * the compile options and the toolchain versions the output depends on
    #   (the metanorma/isodoc/lutaml/relaton/asciidoctor gems, Ruby, and the
    #   Gemfile.lock the build ran under).
    #
    # A reference that cannot be resolved statically -- an include or asset
    # target using an attribute no scanned file defines, for instance -- is
    # reported in {#unresolved}. Callers can diagnose those or treat the
    # closure as incomplete (refuse to reuse a cache keyed on it); the digest
    # still covers the raw reference so a change to its spelling changes it.
    #
    # The digest is {ArtifactStore.content_hash} over the canonical closure
    # inputs, so the same closure always yields the same 16-hex content hash.
    class InputClosure
      INCLUDE = /^include::([^\[\n]+)\[/
      EMBED = /^embed::([^\[\n]+)\[/
      ASSET = /(?<![A-Za-z0-9_-])(?:image|audio|video):{1,2}([^\[\n]+?)\[/
      REGISTER = /^:update-records:[ \t]*(\S[^\n]*?)[ \t]*$|
                  update-records=(?:"([^"\n]+)"|'([^'\n]+)'|([^,\]\s]+))/x
      ATTRIBUTE = /\A:([A-Za-z0-9_][A-Za-z0-9_-]*):[ \t]*(.*?)[ \t]*\z/
      ATTRIBUTE_REFERENCE = /\{([A-Za-z0-9_][A-Za-z0-9_-]*)\}/
      URI = %r{\A(?:[a-z][a-z0-9+.-]*://|data:|mailto:|//|#)}i
      TOOLCHAIN_GEMS = %w[
        metanorma isodoc lutaml moxml relaton asciidoctor mn2pdf liquid
        precono plurimath
      ].freeze
      SUBSTITUTION_PASSES = 5

      attr_reader :source, :root, :compile_options

      # @param source [String] the document source file
      # @param root [String, nil] the directory the compile anchors relative
      #   asset paths at (Asciidoctor's base_dir); the source's directory
      #   when nil
      # @param compile_options [Hash] options that affect the compiled output
      # @param toolchain [Object, nil] explicit toolchain fingerprint;
      #   discovered from the running gems and Gemfile.lock when nil
      # @param lockfile [String, false, nil] Gemfile.lock path; discovered
      #   from BUNDLE_GEMFILE / Bundler / the source tree when nil, disabled
      #   when false
      def initialize(source, root: nil, compile_options: {}, toolchain: nil,
                     lockfile: nil)
        @source = norm(File.expand_path(source.to_s))
        @root = if root.to_s.empty?
                  File.dirname(@source)
                else
                  norm(File.expand_path(root.to_s))
                end
        @compile_options = compile_options || {}
        @toolchain = toolchain
        @lockfiles = resolve_lockfiles(lockfile)
        @attributes = {}
        @files = []
        @unresolved = []
        @digest = nil
      end

      # Absolute paths of every file in the closure, sorted: the source, its
      # include/embed/glob closure, update registers and local assets. A
      # target that does not exist yet is listed too (its absence is part of
      # the closure).
      def files
        compute!
        @files
      end

      # Files outside the source closure whose content still determines the
      # output: the toolchain's Gemfile.lock, when one is present.
      def toolchain_files
        @toolchain_files ||= @lockfiles.select { |path| File.file?(path) }
          .map { |path| norm(path) }.uniq.sort
      end

      # Every file whose change can change the output.
      def watched_files
        (files + toolchain_files).uniq
      end

      # References the closure could not resolve statically, as hashes
      # +{ directive:, target:, source: }+.
      def unresolved
        compute!
        @unresolved
      end

      def complete?
        unresolved.empty?
      end

      # SHA256 content hash (16 hex, via ArtifactStore.content_hash) over
      # the closure files, glob patterns, unresolved references, compile
      # options and toolchain versions.
      def digest
        @digest ||= ArtifactStore.content_hash(*digest_inputs)
      end

      private

      def compute!
        return if @computed

        @file_set = Set.new
        @queue = []
        @pending = []
        @seen_scan = Set.new
        @glob_patterns = []
        @attributes = builtin_attributes
        @unresolved = []
        root_files.each do |path|
          add_file(path)
          enqueue(path, File.dirname(path)) if adoc?(path) && File.file?(path)
        end
        drain_queue
        resolve_pending
        @files = @file_set.to_a.sort
        @unresolved = @unresolved.uniq.sort_by do |entry|
          [entry[:source], entry[:directive], entry[:target]]
        end
        @computed = true
      end

      def root_files
        roots = [@source]
        if @source.end_with?(".xml")
          sibling = @source.sub(/\.xml\z/, ".adoc")
          roots << sibling if sibling != @source && File.exist?(sibling)
        end
        roots
      end

      def adoc_root
        @adoc_root ||= if @source.end_with?(".adoc")
                         @source
                       else
                         sibling = @source.sub(/\.xml\z/, ".adoc")
                         if sibling != @source && File.exist?(sibling)
                           sibling
                         else
                           @source
                         end
                       end
      end

      def builtin_attributes
        doc = adoc_root
        {
          "docdir" => File.dirname(doc),
          "docfile" => doc,
          "docname" => File.basename(doc, File.extname(doc)),
        }
      end

      def add_file(path)
        path.nil? || path.empty? or @file_set << path
      end

      def enqueue(path, register_base)
        @seen_scan.include?(path) and return
        @seen_scan << path
        @queue << [path, register_base]
      end

      def adoc?(path)
        path.end_with?(".adoc")
      end

      def drain_queue
        until @queue.empty?
          path, register_base = @queue.shift
          scan(path, register_base)
        end
      end

      def scan(path, register_base)
        text = read_text(path) or return
        collect_attributes(text)
        dir = File.dirname(path)
        text.scan(INCLUDE) do |match|
          handle_target(:include, match[0].strip, path, dir, register_base)
        end
        text.scan(EMBED) do |match|
          handle_target(:embed, match[0].strip, path, dir, register_base)
        end
        text.scan(ASSET) do |match|
          handle_target(:asset, match[0].strip, path, dir, register_base)
        end
        text.scan(REGISTER) do |match|
          raw = match.compact.first.to_s.strip
          handle_target(:update_records, raw, path, dir, register_base)
        end
      end

      def read_text(path)
        File.read(path, encoding: "UTF-8").scrub
      rescue SystemCallError, IOError
        nil
      end

      def collect_attributes(text)
        text.each_line do |line|
          match = line.chomp.match(ATTRIBUTE) or next
          value = match[2].to_s
          value.empty? or @attributes[match[1]] = value
        end
      end

      def handle_target(directive, raw, path, dir, register_base)
        return if raw.empty?

        target, unresolved = substitute(raw)
        if unresolved
          @pending << { directive: directive, target: raw, source: path,
                        dir: dir, register_base: register_base }
          return
        end
        dispatch(directive, target, dir, register_base)
      end

      def dispatch(directive, target, dir, register_base)
        case directive
        when :include, :embed
          resolve_document_target(target, dir, register_base)
        when :asset
          resolve_asset(target, dir)
        when :update_records
          add_file(norm(File.expand_path(target, register_base)))
        end
      end

      def resolve_document_target(target, dir, register_base)
        return if target.match?(URI)

        if target.include?("*")
          pattern = File.expand_path(target, dir)
          @glob_patterns << pattern
          Dir.glob(pattern).each do |match|
            next unless File.file?(match)

            file = norm(match)
            add_file(file)
            enqueue(file, register_base) if adoc?(file)
          end
        else
          file = norm(File.expand_path(target, dir))
          add_file(file)
          enqueue(file, register_base) if adoc?(file) && File.file?(file)
        end
      end

      def resolve_asset(target, dir)
        return if target.empty? || target.match?(URI)

        if target.include?("*")
          pattern = File.expand_path(target, @root)
          @glob_patterns << pattern
          Dir.glob(pattern).each do |match|
            add_file(norm(match)) if File.file?(match)
          end
          return
        end
        candidates = asset_candidates(target, dir)
        add_file(norm(candidates.find { |path| File.exist?(path) } ||
                      candidates.first))
      end

      # Asciidoctor resolves an image target as imagesdir/target against the
      # document base_dir; the including file's directory is a fallback for
      # documents whose assets sit beside the source instead.
      def asset_candidates(target, dir)
        imagesdir = resolved_attribute("imagesdir").to_s
        joined = imagesdir.empty? ? target : File.join(imagesdir, target)
        bases = [@root, dir, File.dirname(adoc_root)].uniq
        bases.map { |base| File.expand_path(joined, base) }.uniq
      end

      def resolved_attribute(name)
        value = @attributes[name]
        return nil if value.nil?

        text, unresolved = substitute(value)
        unresolved ? nil : text
      end

      def substitute(raw)
        return [raw, false] unless raw.include?("{")

        text = raw
        SUBSTITUTION_PASSES.times do
          replaced = text.gsub(ATTRIBUTE_REFERENCE) do |match|
            @attributes.fetch(Regexp.last_match(1), match)
          end
          break if replaced == text

          text = replaced
        end
        [text, text.match?(ATTRIBUTE_REFERENCE)]
      end

      def resolve_pending
        loop do
          break if @pending.empty?

          progressed = false
          remaining = []
          @pending.each do |entry|
            target, unresolved = substitute(entry[:target])
            if unresolved
              remaining << entry
              next
            end
            progressed = true
            dispatch(entry[:directive], target, entry[:dir],
                     entry[:register_base])
          end
          @pending = remaining
          until @queue.empty?
            path, register_base = @queue.shift
            scan(path, register_base)
            progressed = true
          end
          break unless progressed
        end
        @pending.each do |entry|
          @unresolved << {
            directive: entry[:directive].to_s,
            target: entry[:target],
            source: entry[:source],
          }
        end
      end

      def digest_inputs
        @digest_inputs ||= begin
          compute!
          entries = files.map { |path| file_entry(path) }
          @glob_patterns.uniq.sort.each do |pattern|
            entries << "glob\0#{pattern}"
          end
          unresolved.each do |entry|
            entries << "unresolved\0#{entry[:directive]}\0" \
                       "#{entry[:target]}\0#{entry[:source]}"
          end
          entries << "options\0#{canonical(@compile_options)}"
          entries << "toolchain\0#{canonical(toolchain_signature)}"
          entries
        end
      end

      def file_entry(path)
        if File.file?(path)
          "file\0#{path}\0#{Digest::SHA256.file(path).hexdigest}"
        else
          "missing\0#{path}"
        end
      end

      def canonical(value)
        case value
        when Hash
          "{" +
            value.map do |key, item|
              "#{canonical(key.to_s)}=>#{canonical(item)}"
            end.sort.join(",") + "}"
        when Array
          "[#{value.map { |item| canonical(item) }.join(',')}]"
        when Set
          canonical(value.to_a.sort_by(&:to_s))
        when Symbol
          canonical(value.to_s)
        when String, Numeric, true, false, nil
          value.inspect
        else
          value.to_s.inspect
        end
      end

      def toolchain_signature
        @toolchain || {
          "ruby" => RUBY_VERSION,
          "metanorma" => version_of("Metanorma", :VERSION),
          "isodoc" => version_of("IsoDoc", :VERSION),
          "gems" => loaded_toolchain_gems,
          "lockfiles" => lockfile_signatures,
        }
      end

      def version_of(namespace, constant)
        return nil unless Object.const_defined?(namespace)

        mod = Object.const_get(namespace)
        mod.const_defined?(constant) ? mod.const_get(constant) : nil
      end

      def loaded_toolchain_gems
        return {} unless defined?(Gem) && Gem.respond_to?(:loaded_specs)

        Gem.loaded_specs.to_h do |name, spec|
          next [name, nil] unless toolchain_gem?(name)

          [name, spec.version.to_s]
        end.compact
      end

      def toolchain_gem?(name)
        TOOLCHAIN_GEMS.any? do |prefix|
          name == prefix || name.start_with?("#{prefix}-")
        end
      end

      def lockfile_signatures
        @lockfiles.select { |path| File.file?(path) }.sort.to_h do |path|
          [path, Digest::SHA256.file(path).hexdigest]
        end
      end

      def resolve_lockfiles(lockfile)
        return [] if lockfile == false
        return [lockfile.to_s] unless lockfile.nil?

        paths = []
        explicit = ENV["BUNDLE_GEMFILE"].to_s
        paths << "#{explicit}.lock" unless explicit.empty?
        if defined?(Bundler) && Bundler.respond_to?(:default_lockfile)
          begin
            paths << Bundler.default_lockfile.to_s
          rescue StandardError
            nil
          end
        end
        paths << find_lockfile(@root)
        paths << find_lockfile(File.dirname(@source))
        paths.compact.reject(&:empty?).select { |path| File.file?(path) }
          .uniq
      end

      def find_lockfile(dir)
        current = File.expand_path(dir.to_s)
        loop do
          candidate = File.join(current, "Gemfile.lock")
          return candidate if File.file?(candidate)

          parent = File.dirname(current)
          parent == current and break
          current = parent
        end
        nil
      end

      # Resolve symlinks the same way for the root and member paths.
      def norm(path)
        File.exist?(path) ? File.realpath(path) : path
      end
    end
  end
end
