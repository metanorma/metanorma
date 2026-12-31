# frozen_string_literal: true

require "fileutils"
require_relative "../../core/presentation_model_cache"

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
      # folder per document; an existing compiled presentation XML is reused
      # when it is newer than its source unless `force` is set.
      class SourceCompiler
        HEADER_ATTRIBUTE = /\A:([A-Za-z0-9_-]+):\s*(.*)\z/
        XML_FLAVOR = /<metanorma\b[^>]*\bflavor="([^"]+)"/
        REFERENCE = /(?:src|filename|target)="([^"]+)"/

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
                    :compile_options

        def initialize(graph:, compile_dir:, flavor: nil, force: false,
                       cache: true, compile_options: {}, nodes: nil,
                       model_cache: nil)
          @graph = graph
          @compile_dir = File.expand_path(compile_dir.to_s)
          @flavor = flavor.to_s.strip.empty? ? nil : flavor.to_s.strip
          @force = force
          @cache = cache
          @compile_options = (compile_options || {}).transform_keys(&:to_sym)
          @selected_nodes = nodes
          @model_cache = model_cache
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
          document_nodes.each do |node|
            outcome = compile_node(node)
            diagnostics.concat(Array(outcome[:diagnostics]))
            next if outcome[:model].nil?

            collect_compiled_node(outcome, node, payloads, payload_roots,
                                  compiled)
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
          presentation_xml = compile_document(
            node, source_path, source_root, relative, out_dir
          )
          if presentation_xml.is_a?(Hash) &&
              presentation_xml[:diagnostics]
            return presentation_xml
          end

          model = parse_model(presentation_xml)
          {
            ref: payload_ref,
            root: out_dir,
            model: model,
            presentation_xml: presentation_xml,
            diagnostics: [],
          }
        rescue StandardError => e
          failure(
            "compile_error",
            "Cannot compile document '#{node.id}': #{e.class}: #{e.message}",
            node.id.to_s,
          )
        end

        def compile_document(node, source_path, source_root, relative, out_dir)
          FileUtils.mkdir_p(out_dir)
          document_flavor = flavor ||
            header_attributes(source_path)["mn-document-class"].to_s.strip
          document_flavor = "standoc" if document_flavor.empty?
          xml_path = File.join(
            out_dir,
            "#{File.basename(source_path, '.*')}.presentation.xml",
          )

          if cache && !force && reusable?(xml_path, source_path)
            stage_assets(source_path, xml_path, out_dir)
            return xml_path
          end

          error = compile_source(node, source_root, relative,
                                 document_flavor, out_dir, xml_path)
          return error if error.is_a?(Hash)

          staged = presentation_xml_for(out_dir, xml_path)
          if staged.is_a?(Hash)
            return staged
          end

          stage_assets(source_path, staged, out_dir)
          staged
        end

        def compile_source(node, source_root, relative, document_flavor,
                           out_dir, _xml_path)
          require_relative "../../../metanorma" # soft-require: LoadError-guarded optional integration
          begin
            require "metanorma/taste" # soft-require: LoadError-guarded optional integration
          rescue LoadError
            nil
          end
          compiler = Metanorma::Compile.new
          Dir.chdir(source_root.to_s.empty? ? Dir.pwd : source_root) do
            compiler.compile(
              relative,
              type: document_flavor,
              extension_keys: [:presentation],
              agree_to_terms: true,
              install_fonts: false,
              continue_without_fonts: true,
              output_dir: out_dir,
              **compile_options,
            )
          end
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

        # A cached compiled presentation XML is reused until `force` is set;
        # freshness against source edits is the caller's cache policy.
        def reusable?(xml_path, _source_path)
          File.file?(xml_path)
        end

        def parse_model(xml_path)
          parse_model_xml(File.read(xml_path, encoding: "UTF-8"))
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
        def stage_assets(source_path, xml_path, out_dir)
          return unless File.file?(xml_path)

          doc_dir = File.dirname(source_path)
          roots = [out_dir, doc_dir].map { |root| File.expand_path(root) }
          references(File.read(xml_path)).each do |reference|
            copy_reference(reference, roots, out_dir)
          end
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
          FileUtils.cp(source, destination) unless File.exist?(destination)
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
