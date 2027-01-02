# frozen_string_literal: true

require "digest"
require "fileutils"

module Metanorma
  module Document
    class Builder
      class Source
        # Content-addressed handoff of a parsed CoreModel from an upstream
        # source parse to the model front end (#138). A caller that parses a
        # source with +handoff: true+ (the MXG ceradoc parse stage) receives
        # the same CoreModel the model front end would build, marked with
        # the digest of the source bytes and parser versions. The model
        # front end's {Source.parse} returns that model for an identical
        # parse query instead of parsing the AsciiDoc a second time.
        #
        # The registry is per Ractor: a sequential build and a forked
        # compile worker inherit the parent's registry copy-on-write, and
        # a worker Ractor that parses a document adopts its result back on
        # the caller Ractor. Entries are keyed by the exact source bytes,
        # parse options and parser fingerprint; a query that does not match
        # (including a serialized compile copy) falls back to a fresh parse
        # with no change in output.
        module ParseHandoff
          VERSION = "1"
          STORAGE_KEY = :metanorma_document_builder_source_parse_handoff
          INCLUDE_DIRECTIVE = /^include::([^\[]+)\[[^\]]*\]/.freeze
          TEXT_INCLUDE_EXTENSIONS = %w[
            .adoc .ad .asciidoc .txt .md .markdown .xml .json .yaml .yml
          ].freeze
          DIRECTORY_KEY = :metanorma_document_builder_source_parse_handoff_dir
          MARKER_IVAR = :@metanorma_document_builder_source_parse_handoff

          class << self
            def parser_fingerprint
              @parser_fingerprint ||= [
                "source-parse-handoff-#{VERSION}",
                defined?(::Ceradoc::VERSION) ? ::Ceradoc::VERSION.to_s : nil,
                defined?(::Metanorma::VERSION) ? ::Metanorma::VERSION.to_s : nil,
              ].compact.join(":").freeze
            end

            # The content-addressed key of one parse query.
            def key(source:, format: :asciidoc, base_dir: nil,
                    resolve_includes: false, docfile: nil,
                    literal_note_recovery: true)
              digest = Digest::SHA256.new
              fields = [
                parser_fingerprint,
                format.to_s,
                expanded(base_dir),
                resolve_includes == true ? "1" : "0",
                expanded(docfile),
                literal_note_recovery == true ? "1" : "0",
              ]
              fields.each do |field|
                digest << field.to_s << "\0"
              end
              if resolve_includes == true
                digest << "includes\0"
                digest << include_digest(source, base_dir: base_dir,
                                                 docfile: docfile)
                digest << "\0"
              end
              digest << source.to_s
              digest.hexdigest
            end

            # Parse the source with +handoff: true+ and register the
            # resulting CoreModel; the caller keeps the returned model.
            def register(source:, format: :asciidoc, base_dir: nil,
                         resolve_includes: false, docfile: nil,
                         literal_note_recovery: true, model:)
              source_digest = Digest::SHA256.hexdigest(source.to_s)
              handoff_key = key(
                source: source, format: format, base_dir: base_dir,
                resolve_includes: resolve_includes, docfile: docfile,
                literal_note_recovery: literal_note_recovery,
              )
              store(
                handoff_key, model, source_digest,
                options: {
                  format: format.to_s,
                  base_dir: expanded(base_dir),
                  resolve_includes: resolve_includes == true,
                  docfile: expanded(docfile),
                  literal_note_recovery: literal_note_recovery == true,
                },
              )
            end

            # The handed-off model for an identical parse query, else nil.
            # A compile model query may carry the compile-added header
            # +:novalid:+ attribute entry; the source without that single
            # entry is matched against entries parsed from the original
            # source bytes.
            def fetch(source:, format: :asciidoc, base_dir: nil,
                      resolve_includes: false, docfile: nil,
                      literal_note_recovery: true)
              options = {
                format: format, base_dir: base_dir,
                resolve_includes: resolve_includes, docfile: docfile,
                literal_note_recovery: literal_note_recovery,
              }
              entry = lookup(key(source: source, **options))
              return entry if entry

              compile_novalid_variants(source).each do |variant|
                entry = lookup(key(source: variant, **options))
                return entry if entry
              end

              nil
            end

            # Adopt a handed-off model on this Ractor (e.g. a parse
            # result returned from a worker Ractor), keyed by the marker
            # the parsing Ractor attached.
            def adopt(model)
              marker = marker(model)
              return nil unless valid_marker?(marker)

              storage[marker[:key]] = model
              model
            end

            # Register an already parsed, marked model under a compile
            # query when its source bytes match the source the model was
            # parsed from (or the compile-added novalid variant). Used by
            # compile-documents before a worker-Ractor/fork compile.
            def register_for_compile(model, source:, format: :asciidoc,
                                     base_dir: nil, resolve_includes: false,
                                     docfile: nil, literal_note_recovery: true)
              marker = marker(model)
              return nil unless valid_marker?(marker)

              options = {
                format: format.to_s,
                base_dir: expanded(base_dir),
                resolve_includes: resolve_includes == true,
                docfile: expanded(docfile),
                literal_note_recovery: literal_note_recovery == true,
              }
              return nil unless marker[:options] == options

              digest = Digest::SHA256.hexdigest(source.to_s)
              matched = marker[:source_digest] == digest
              unless matched
                matched = compile_novalid_variants(source).any? do |variant|
                  marker[:source_digest] == Digest::SHA256.hexdigest(variant)
                end
              end
              return nil unless matched

              handoff_key = key(
                source: source, format: format, base_dir: base_dir,
                resolve_includes: resolve_includes, docfile: docfile,
                literal_note_recovery: literal_note_recovery,
              )
              storage[handoff_key] = model
              model
            end

            def handed_off?(model)
              valid_marker?(marker(model))
            end

            # Write a marked model to a content-addressed handoff directory
            # for a worker Ractor compile (the worker has its own Ractor
            # storage and reads the entry by the same key).
            def export_for_compile(model, dir:, source:, format: :asciidoc,
                                   base_dir: nil, resolve_includes: false,
                                   docfile: nil, literal_note_recovery: true)
              registered = register_for_compile(
                model, source: source, format: format, base_dir: base_dir,
                       resolve_includes: resolve_includes, docfile: docfile,
                       literal_note_recovery: literal_note_recovery,
              )
              return nil unless registered

              handoff_key = key(
                source: source, format: format, base_dir: base_dir,
                resolve_includes: resolve_includes, docfile: docfile,
                literal_note_recovery: literal_note_recovery,
              )
              FileUtils.mkdir_p(dir)
              path = File.join(dir, "#{handoff_key}.bin")
              tmp = "#{path}.tmp.#{Process.pid}"
              File.binwrite(tmp, Marshal.dump(model))
              File.rename(tmp, path)
              handoff_key
            rescue StandardError
              nil
            end

            # Expose one content-addressed handoff directory to the block
            # on this Ractor (a worker Ractor compile reads the entries
            # the compile parent exported).
            def with_directory(dir)
              previous = Ractor.current[DIRECTORY_KEY]
              Ractor.current[DIRECTORY_KEY] = dir.to_s
              yield
            ensure
              Ractor.current[DIRECTORY_KEY] = previous
            end

            def clear!
              Ractor.current[STORAGE_KEY] = {}
            end

            private

            def storage
              Ractor.current[STORAGE_KEY] ||= {}
            end

            def lookup(handoff_key)
              storage[handoff_key] || load_from_directory(handoff_key)
            end

            def load_from_directory(handoff_key)
              dir = Ractor.current[DIRECTORY_KEY]
              return nil if dir.nil? || dir.empty?

              path = File.join(dir, "#{handoff_key}.bin")
              return nil unless File.file?(path)

              model = Marshal.load(File.binread(path)) # rubocop:disable Security/MarshalLoad
              return nil unless valid_marker?(marker(model))

              storage[handoff_key] = model
            rescue StandardError
              nil
            end

            def marker(model)
              return nil unless model.respond_to?(:instance_variable_get)

              model.instance_variable_get(MARKER_IVAR)
            end

            def valid_marker?(marker)
              marker.is_a?(Hash) &&
                marker[:version] == VERSION &&
                marker[:parser] == parser_fingerprint
            end

            def store(handoff_key, model, source_digest, options: {})
              if model.respond_to?(:instance_variable_set)
                model.instance_variable_set(
                  MARKER_IVAR,
                  {
                    version: VERSION,
                    parser: parser_fingerprint,
                    key: handoff_key,
                    source_digest: source_digest,
                    options: options,
                  },
                )
              end
              storage[handoff_key] = model
              model
            end

            def expanded(path)
              text = path.to_s
              text.empty? ? "" : File.expand_path(text)
            end

            # The digest of the include tree reachable from +source+ under
            # +base_dir+/+docfile+: the parse result depends on the bytes of
            # every included file, not only the root source, so a changed
            # include must never reuse a handed-off CoreModel of the old
            # include contents.
            def include_digest(source, base_dir:, docfile:)
              digest = Digest::SHA256.new
              base = expanded(base_dir)
              doc = expanded(docfile)
              start = doc.empty? ? base : File.dirname(doc)
              dirs = [start, base].reject(&:empty?).uniq
              visited = {}
              walk_include_digest(source.to_s, dirs, base, digest, visited)
              digest.hexdigest
            end

            def walk_include_digest(text, dirs, base, digest, visited)
              text.each_line do |line|
                match = line.match(INCLUDE_DIRECTIVE)
                next unless match

                target = match[1].strip
                next if target.empty?

                paths = include_paths(target, dirs)
                if paths.empty?
                  digest << "unresolved\0#{target}\0"
                  fallback_include_digest(base, digest, visited)
                  next
                end
                paths.sort.each do |path|
                  digest_include_file(path, base, digest, visited)
                end
              end
            end

            def digest_include_file(path, base, digest, visited)
              return if visited[path]
              visited[path] = true
              return unless File.file?(path)

              content = File.binread(path)
              digest << "include\0#{path}\0#{Digest::SHA256.hexdigest(content)}\0"
              nested = content.dup.force_encoding(Encoding::UTF_8)
              return unless nested.valid_encoding?

              dirs = [File.dirname(path), base].reject(&:empty?).uniq
              walk_include_digest(nested, dirs, base, digest, visited)
            rescue SystemCallError, IOError
              nil
            end

            def include_paths(target, dirs)
              paths = []
              glob = target.match?(/[*?\[\]{}]/)
              dirs.each do |dir|
                candidate = File.expand_path(target, dir)
                if glob
                  paths.concat(Dir.glob(candidate).select { |path| File.file?(path) })
                elsif File.file?(candidate)
                  paths << candidate
                end
              end
              paths.uniq
            rescue StandardError
              []
            end

            # An include target with an unresolved attribute/glob reference
            # cannot be resolved statically; hash the textual include sources
            # under the base directory so any change still invalidates the
            # handoff key (a cache miss is always safe).
            def fallback_include_digest(base, digest, visited)
              return if base.empty? || !Dir.exist?(base)

              Dir.glob(File.join(base, "**", "*")).sort.each do |path|
                next if visited[path]
                next unless File.file?(path)
                next unless TEXT_INCLUDE_EXTENSIONS.include?(File.extname(path).downcase)

                digest_include_file(path, base, digest, visited)
              end
            rescue StandardError
              nil
            end

            # Reconstruct the original source bytes from a compile model
            # query that carries the header +:novalid:+ attribute entry
            # appended by the compile front end. Header.header strips the
            # blank line separator the source may have had after its
            # header, so the candidates cover the separator forms.
            def compile_novalid_variants(source)
              text = source.to_s
              return [] unless text.include?(":novalid:")

              require_relative "../../../input/header"
              header, rest = ::Metanorma::Input::Header.header(text)
              return [] unless header&.end_with?(":novalid:\n")

              base = header.delete_suffix(":novalid:\n")
              [
                "#{base}#{rest}",
                "#{base}\n#{rest}",
                "#{base}\n\n#{rest}",
              ].uniq
            rescue StandardError, LoadError
              []
            end
          end
        end
      end
    end
  end
end
