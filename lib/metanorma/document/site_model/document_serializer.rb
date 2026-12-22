# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Serializes a SiteModel as per-document model XML (`kind: document`):
      # one compiled presentation XML file per route at the route's file
      # path (for example `documents/<slug>/document.xml`). Routes without a
      # compiled presentation XML source are reported as warnings and emit no
      # file.
      class DocumentSerializer
        KIND = "document"
        MEDIA_TYPE = "application/xml"

        # rubocop:disable Metrics/ParameterLists
        def initialize(model,
                       presentation_xmls: nil,
                       presentation_sources: nil,
                       presentation_xml_sources: nil,
                       source_roots: nil,
                       payload_roots: nil,
                       payloads: nil,
                       **options)
          @model = model
          @presentation_xmls = normalize_sources_map(
            presentation_xmls || presentation_sources ||
              presentation_xml_sources ||
              options[:compiled_presentation_xmls] ||
              options[:compiled] || {},
          )
          @source_roots = normalize_sources_map(
            source_roots || options[:presentation_xml_roots] ||
              options[:presentation_roots] || {},
          )
          @payload_roots = normalize_sources_map(
            payload_roots || options[:root] || options[:roots] || {},
          )
          @payloads = payloads || options[:payloads] || {}
          @options = options
        end

        attr_reader :model

        def emit
          diagnostics = Array(@model.diagnostics).dup
          files = []
          Array(@model.routes).each do |route|
            unless valid_route_path?(route)
              diagnostics << error(
                "unsafe_document_model_path",
                "Route '#{route.path}' has unsafe file path " \
                "'#{route.file_path}'",
                route.path.to_s,
                {
                  "path" => route.path.to_s,
                  "file_path" => route.file_path.to_s,
                },
              )
              next
            end

            source = presentation_xml_for(route)
            if source.nil?
              diagnostics << warning(
                "missing_document_model_source",
                "Route '#{route.path}' has no compiled presentation XML; " \
                "no document model file emitted",
                route.path.to_s,
                {
                  "route" => route.path.to_s,
                  "file_path" => route.file_path.to_s,
                  "entry_ids" => Array(route.entry_ids),
                },
              )
              next
            end
            files << RenderHelpers.file(route.file_path, File.binread(source),
                                        MEDIA_TYPE)
          end
          return EmitResult.new(files: [], diagnostics: dedupe(diagnostics)) if
            diagnostics.any?(&:error?)

          EmitResult.new(files: files, diagnostics: dedupe(diagnostics))
        end

        private

        def valid_route_path?(route)
          FileWriter.safe?(route.file_path.to_s)
        end

        def presentation_xml_for(route)
          @model.entries_for_route(route).each do |entry|
            source_keys(entry).each do |key|
              found = resolve_source_key(key)
              return found.first unless found.empty?
            end
          end
          nil
        end

        def source_keys(entry)
          keys = []
          keys << entry.payload&.ref
          keys << entry.id
          keys << entry.canonical_identity
          keys.map { |key| strip_fragment(key) }.reject(&:empty?).uniq
        end

        def resolve_source_key(key)
          paths = lookup_sources(@presentation_xmls, key)
          return paths unless paths.empty?

          paths = lookup_sources(@source_roots, key)
          return paths unless paths.empty?

          lookup_sources(@payload_roots, key)
        end

        def lookup_sources(map, key)
          value = map[key]
          return [] if value.nil?

          Array(value).flat_map { |item| source_paths(item) }.uniq
        end

        def source_paths(value)
          path = value.to_s.strip
          return [] if path.empty?
          return [path] if File.file?(path)

          if File.directory?(path)
            found = Dir.glob(File.join(path, "*.presentation.xml")).sort
            found = Dir.glob(File.join(path, "*.xml")).sort if found.empty?
            return found
          end

          []
        end

        def normalize_sources_map(value)
          case value
          when Hash
            value.each_with_object({}) do |(key, item), map|
              name = strip_fragment(key)
              map[name] = item unless name.empty?
            end
          when Array
            value.each_with_object({}) do |item, map|
              source_map_keys(item).each { |key| map[key] ||= item }
            end
          else
            source_map_keys(value).to_h { |key| [key, value] }
          end
        end

        def source_map_keys(item)
          path = item.to_s.strip
          return [] if path.empty?

          base = File.basename(path)
          keys = [path, base]
          if base.end_with?(".presentation.xml")
            keys << base.delete_suffix(".presentation.xml")
          end
          keys.map { |key| strip_fragment(key) }.reject(&:empty?).uniq
        end

        def strip_fragment(value)
          value.to_s.split("#", 2).first.to_s.strip
        end

        def dedupe(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |item, result|
            key = [item.code.to_s, item.subject.to_s, item.message.to_s]
            next if seen[key]

            seen[key] = true
            result << item
          end
        end

        def warning(code, message, subject, details = {})
          Collection::Diagnostic.new(
            code: code, severity: "warning", message: message,
            subject: subject.to_s, details: details,
          )
        end

        def error(code, message, subject, details = {})
          Collection::Diagnostic.new(
            code: code, severity: "error", message: message,
            subject: subject.to_s, details: details,
          )
        end
      end
    end
  end
end
