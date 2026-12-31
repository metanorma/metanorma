# frozen_string_literal: true

require "concurrent-ruby"
require "fileutils"
require "json"
require_relative "../../core/presentation_model_cache"
require_relative "../../collection/input_closure"

module Metanorma
  module Document
    module Collection
      # Compiles the AsciiDoc source documents referenced by a collection
      # graph to presentation XML models, and returns the payload index the
      # site pipeline consumes (payload reference -> model, payload root).
      #
      # The compilation flavor comes from the source's `:mn-document-class:`
      # header attribute unless configured explicitly. Compiled artifacts and
      # referenced source assets are staged under a cache directory, one
      # folder per document. A cached presentation XML is reused only when
      # the document's complete {InputClosure} digest -- sources, resolved
      # includes/embeds/globs, update registers, local assets, compile
      # options and toolchain versions (metanorma#2059, #2140) -- matches
      # the digest recorded when it was compiled; `force` recompiles
      # unconditionally.
      class SourceCompiler
        HEADER_ATTRIBUTE = /\A:([A-Za-z0-9_-]+):\s*(.*)\z/
        XML_FLAVOR = /<metanorma\b[^>]*\bflavor="([^"]+)"/
        REFERENCE = /(?:src|filename|target)="([^"]+)"/
        DEFAULT_WORKERS = 4
        CLOSURE_SUFFIX = ".input-closure"
        ASSETS_SUFFIX = ".assets.json"

        # Compilation result: payload models keyed by payload ref, their
        # source asset roots, the compiled documents and typed diagnostics.
        class Result
          attr_reader :payloads, :payload_roots, :compiled, :diagnostics

          def initialize(payloads: {}, payload_roots: {}, compiled: [],
                         diagnostics: [])
            @payloads = payloads
            @payload_roots = payload_roots
            @compiled = compiled
            @diagnostics = diagnostics
          end

          def valid?
            diagnostics.none?(&:error?)
          end

          def errors
            diagnostics.select(&:error?)
          end

          def error_codes
            errors.map(&:code)
          end
        end

        attr_reader :graph, :compile_dir, :flavor, :force, :cache,
                    :compile_options, :workers

        def initialize(graph:, compile_dir:, flavor: nil, force: false,
                       cache: true, compile_options: {}, nodes: nil,
                       model_cache: nil, workers: nil, toolchain: nil)
          @graph = graph
          @compile_dir = File.expand_path(compile_dir.to_s)
          @flavor = flavor.to_s.strip.empty? ? nil : flavor.to_s.strip
          @force = force
          @cache = cache
          @compile_options = (compile_options || {}).transform_keys(&:to_sym)
          @selected_nodes = nodes
          @model_cache = model_cache
          @workers = normalize_workers(workers)
          @toolchain = toolchain
        end

        def compile
          owned_cache = @model_cache.nil?
          @model_cache ||= Metanorma::Core::PresentationModelCache.new
          diagnostics = []
          payloads = {}
          payload_roots = {}
          compiled = []

          Metanorma::Core::PresentationModelCache.with(@model_cache) do
            compile_nodes(diagnostics, payloads, payload_roots, compiled)
          end

          Result.new(
            payloads: payloads,
            payload_roots: payload_roots,
            compiled: compiled,
            diagnostics: dedupe(diagnostics),
          )
        ensure
          if owned_cache
            @model_cache&.clear
            @model_cache = nil
          end
        end

        def compile_nodes(diagnostics, payloads, payload_roots, compiled)
          nodes = document_nodes
          outcomes = compile_outcomes(nodes)
          outcomes.each_with_index do |outcome, index|
            diagnostics.concat(Array(outcome[:diagnostics]))
            next if outcome[:model].nil?

            collect_compiled_node(outcome, nodes[index], payloads,
                                  payload_roots, compiled)
          end
        end

        def collect_compiled_node(outcome, node, payloads, payload_roots,
                                  compiled)
          ref = outcome[:ref]
          payloads[ref] = outcome[:model]
          payload_roots[ref] = outcome[:root]
          compiled << {
            "node" => node.id.to_s,
            "ref" => ref,
            "presentation_xml" => outcome[:presentation_xml],
          }
        end

        private

        def normalize_workers(workers)
          count = workers.nil? ? default_workers : workers.to_i
          count.positive? ? count : 1
        end

        def default_workers
          [Concurrent.processor_count, DEFAULT_WORKERS].min
        end

        # Compile every document, in parallel over a bounded thread pool
        # (the same worker model the collection renderer uses). Results are
        # kept in document order so diagnostics and payloads stay
        # deterministic. Flavors load on the calling thread first: the
        # processor registry is not safe to mutate concurrently.
        def compile_outcomes(nodes)
          return [] if nodes.empty?
          return nodes.map { |node| compile_node_safely(node) } if
            @workers <= 1 || nodes.size == 1

          preload_flavors(nodes)
          results = Array.new(nodes.size)
          pool = Concurrent::FixedThreadPool.new(@workers)
          nodes.each_with_index do |node, index|
            pool.post { results[index] = compile_node_safely(node) }
          end
          pool.shutdown
          pool.wait_for_termination
          results.each_with_index.map do |outcome, index|
            outcome || failure(
              "compile_error",
              "Document '#{nodes[index].id}' produced no compile result",
              nodes[index].id.to_s,
            )
          end
        end

        def preload_flavors(nodes)
          require_relative "../../../metanorma"
          nodes.filter_map do |node|
            source_path, = source_for(node)
            source_path && File.file?(source_path) and
              document_flavor_for(source_path)
          end.uniq.each { |document_flavor| preload_flavor(document_flavor) }
        rescue LoadError
          nil
        end

        def preload_flavor(document_flavor)
          Metanorma::Compile.new.load_flavor(document_flavor)
        rescue SystemExit, StandardError, LoadError
          nil
        end

        def compile_node_safely(node)
          compile_node(node)
        rescue StandardError, SystemExit => e
          failure(
            "compile_error",
            "Cannot compile document '#{node.id}': #{e.class}: #{e.message}",
            node.id.to_s,
          )
        end

        def document_nodes
          source = @selected_nodes.nil? ? graph&.nodes : @selected_nodes
          Array(source).select do |node|
            node.kind.to_s == "document" && !source_for(node).nil?
          end
        end

        # [source path, source root, source relative path].
        def source_for(node)
          binding = Array(node.source_bindings).find do |item|
            item.path.to_s.end_with?(".adoc")
          end
          return nil if binding.nil?

          root = binding.root.to_s
          path = binding.path.to_s
          root = File.expand_path(root) unless root.empty?
          source_path = if root.empty?
                          File.expand_path(path)
                        else
                          File.expand_path(path, root)
                        end
          [source_path, root, path]
        end

        def compile_node(node)
          source_path, source_root, relative = source_for(node)
          unless File.file?(source_path)
            return failure(
              "source_file_missing",
              "Source file '#{source_path}' for document '#{node.id}' " \
              "was not found",
              source_path,
            )
          end

          payload_ref = node.payload&.ref.to_s
          payload_ref = relative if payload_ref.empty?
          if node.payload.nil? || node.payload.ref.to_s.empty?
            node.payload = PayloadReference.new(
              family: "metanorma-document",
              ref: payload_ref,
              media_type: "application/vnd.metanorma+adoc",
            )
          end

          doc_key = Graph.slug(node.id.to_s)
          doc_key = "document" if doc_key.empty?
          out_dir = File.join(compile_dir, doc_key)
          document_flavor = document_flavor_for(source_path)
          closure = input_closure(source_path, source_root, document_flavor)
          diagnostics = closure_diagnostics(node, closure)
          presentation = compile_document(
            node, source_path, source_root, out_dir, document_flavor, closure
          )
          return presentation if presentation.is_a?(Hash)

          xml_path, xml = presentation
          model = parse_model(xml_path, xml)
          {
            ref: payload_ref,
            root: out_dir,
            model: model,
            presentation_xml: xml_path,
            diagnostics: diagnostics,
          }
        rescue StandardError => e
          failure(
            "compile_error",
            "Cannot compile document '#{node.id}': #{e.class}: #{e.message}",
            node.id.to_s,
          )
        end

        def document_flavor_for(source_path)
          value = flavor ||
            header_attributes(source_path)["mn-document-class"].to_s.strip
          value.empty? ? "standoc" : value
        end

        def input_closure(source_path, source_root, document_flavor)
          options = {
            flavor: document_flavor,
            extension_keys: [:presentation],
            agree_to_terms: true,
            install_fonts: false,
            continue_without_fonts: true,
            options: compile_options,
          }
          Metanorma::Collection::InputClosure.new(
            source_path,
            root: base_dir_for(source_root),
            compile_options: options,
            toolchain: @toolchain,
          )
        end

        def base_dir_for(source_root)
          source_root.to_s.empty? ? Dir.pwd : source_root
        end

        def closure_diagnostics(node, closure)
          closure.unresolved.map do |entry|
            Diagnostic.new(
              code: "unresolved_input_dependency",
              severity: "warning",
              message: "Document '#{node.id}' has an unresolved input " \
                       "dependency: #{entry[:directive]} " \
                       "'#{entry[:target]}' (from #{entry[:source]})",
              subject: node.id.to_s,
              details: {
                "directive" => entry[:directive].to_s,
                "target" => entry[:target].to_s,
                "source" => entry[:source].to_s,
              },
            )
          end
        end

        def compile_document(node, source_path, source_root, out_dir,
                             document_flavor, closure)
          FileUtils.mkdir_p(out_dir)
          xml_path = File.join(
            out_dir,
            "#{File.basename(source_path, '.*')}.presentation.xml",
          )

          if cache && !force && reusable?(xml_path, closure)
            return cached_document(source_path, xml_path, out_dir)
          end

          error = compile_source(node, source_path, source_root,
                                 document_flavor, out_dir)
          return error if error.is_a?(Hash)

          staged = presentation_xml_for(out_dir, xml_path)
          if staged.is_a?(Hash)
            return staged
          end

          xml = File.read(staged, encoding: "UTF-8")
          refs = references(xml)
          record_asset_references(staged, refs)
          stage_asset_references(refs, source_path, out_dir)
          record_closure_digest(staged, closure)
          [staged, xml]
        end

        def cached_document(source_path, xml_path, out_dir)
          xml = File.read(xml_path, encoding: "UTF-8")
          refs = cached_asset_references(xml_path) || references(xml)
          stage_asset_references(refs, source_path, out_dir)
          [xml_path, xml]
        end

        # Compiles the document from its absolute source path with an
        # explicit base_dir, so concurrent compiles never depend on the
        # process working directory.
        def compile_source(node, source_path, source_root, document_flavor,
                           out_dir)
          # soft-require: LoadError-guarded optional integration
          require_relative "../../../metanorma"
          begin
            # soft-require: LoadError-guarded optional integration
            require "metanorma/taste"
          rescue LoadError
            nil
          end
          compiler = Metanorma::Compile.new
          options = {
            type: document_flavor,
            extension_keys: [:presentation],
            agree_to_terms: true,
            install_fonts: false,
            continue_without_fonts: true,
            output_dir: out_dir,
            base_dir: base_dir_for(source_root),
          }
          compiler.compile(source_path, **options, **compile_options)
          compile_errors(node, Array(compiler.errors))
        rescue SystemExit => e
          # the build gate (metanorma#1822) or a validation abort stops
          # this document only: report it, and go on to the next one
          e.success? or compile_errors(node, [e.message.strip])
        rescue LoadError => e
          failure(
            "compile_unavailable",
            "Cannot compile document '#{node.id}': #{e.message}",
            node.id.to_s,
          )
        end

        def compile_errors(node, errors)
          return if errors.empty?

          failure(
            "compile_error",
            "Document '#{node.id}' compiled with errors: " \
            "#{errors.join('; ')}",
            node.id.to_s,
          )
        end

        def presentation_xml_for(out_dir, expected)
          found = Dir.glob(File.join(out_dir, "*.presentation.xml"))
            .reject { |path| path.end_with?(".err.html") }
          return found.first if found.length == 1
          return expected if found.empty? && File.file?(expected)

          if found.length > 1
            return failure(
              "compile_error",
              "Expected one presentation XML in '#{out_dir}', found " \
              "#{found.length}",
              out_dir,
            )
          end

          failure(
            "compile_error",
            "No presentation XML was produced in '#{out_dir}'",
            out_dir,
          )
        end

        # A cached compiled presentation XML is reused only when it was
        # produced from the same complete input closure (metanorma#2059,
        # #2140): same source/include/asset closure, compile options and
        # toolchain versions. A closure with unresolved dependencies is
        # never reused; `force` bypasses the cache.
        def reusable?(xml_path, closure)
          return false unless closure.complete? && File.file?(xml_path)

          digest_path = closure_digest_path(xml_path)
          File.file?(digest_path) &&
            File.read(digest_path, encoding: "UTF-8").strip == closure.digest
        rescue SystemCallError
          false
        end

        def closure_digest_path(xml_path)
          "#{xml_path}#{CLOSURE_SUFFIX}"
        end

        def record_closure_digest(xml_path, closure)
          path = closure_digest_path(xml_path)
          if closure.complete?
            File.write(path, "#{closure.digest}\n", encoding: "UTF-8")
          else
            FileUtils.rm_f(path)
          end
        end

        def parse_model(xml_path, xml = nil)
          parse_model_xml(xml || File.read(xml_path, encoding: "UTF-8"))
        end

        def parse_model_xml(xml)
          step = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
          klass = step.flavor_class(xml_flavor(xml))
          parse_with_cache(xml, klass)
        rescue StandardError
          step ||= Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
          parse_with_cache(xml, step.flavor_class("standoc"))
        end

        def parse_with_cache(xml, klass)
          cache = @model_cache ||
            Metanorma::Core::PresentationModelCache.current
          return klass.from_xml(xml) unless cache

          cache.fetch_model(xml, klass) { klass.from_xml(xml) }
        end

        def xml_flavor(xml)
          head = xml.to_s[0, 4096]
          match = head.match(XML_FLAVOR)
          match && !match[1].to_s.empty? ? match[1].to_s : "standoc"
        end

        # Copies the local files the presentation XML references (images,
        # attachments, generated diagrams) beside the presentation XML so the
        # site builder reads them from one document root.
        def asset_references_path(xml_path)
          "#{xml_path}#{ASSETS_SUFFIX}"
        end

        def record_asset_references(xml_path, refs)
          File.write(asset_references_path(xml_path), JSON.generate(refs),
                     encoding: "UTF-8")
        rescue SystemCallError
          nil
        end

        def cached_asset_references(xml_path)
          path = asset_references_path(xml_path)
          File.file?(path) or return nil
          refs = JSON.parse(File.read(path, encoding: "UTF-8"))
          refs.is_a?(Array) ? refs.map(&:to_s) : nil
        rescue SystemCallError, JSON::ParserError
          nil
        end

        def stage_asset_references(refs, source_path, out_dir)
          doc_dir = File.dirname(source_path)
          roots = [out_dir, doc_dir].map { |root| File.expand_path(root) }
          refs.each { |reference| copy_reference(reference, roots, out_dir) }
        end

        def references(xml)
          xml.scan(REFERENCE).flatten.uniq
        end

        def copy_reference(reference, roots, out_dir)
          return if skip_reference?(reference)

          normalized = reference.delete_prefix("./")
          return unless SiteModel::FileWriter.safe?(normalized)

          source = roots.map { |root| File.expand_path(normalized, root) }
            .find { |candidate| File.file?(candidate) }
          return if source.nil?

          destination = File.expand_path(normalized, out_dir)
          root_prefix = "#{File.expand_path(out_dir)}#{File::SEPARATOR}"
          return unless destination.start_with?(root_prefix)

          FileUtils.mkdir_p(File.dirname(destination))
          return if File.exist?(destination) &&
            FileUtils.compare_file(source, destination)

          FileUtils.cp(source, destination)
        end

        def skip_reference?(reference)
          text = reference.to_s
          text.empty? || text.start_with?("data:", "http://", "https://",
                                          "//", "/", "mailto:") ||
            text.start_with?("#")
        end

        def header_attributes(path)
          attributes = {}
          File.readlines(path).each do |line|
            match = line.chomp.match(HEADER_ATTRIBUTE)
            attributes[match[1]] = match[2].strip if match
          end
          attributes
        end

        def failure(code, message, subject)
          {
            diagnostics: [
              Diagnostic.new(
                code: code,
                severity: "error",
                message: message,
                subject: subject.to_s,
                details: { "compiler" => "metanorma" },
              ),
            ],
            model: nil,
          }
        end

        def dedupe(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |diagnostic, result|
            key = [diagnostic.code.to_s, diagnostic.subject.to_s,
                   diagnostic.message.to_s]
            next if seen[key]

            seen[key] = true
            result << diagnostic
          end
        end
      end
    end
  end
end
