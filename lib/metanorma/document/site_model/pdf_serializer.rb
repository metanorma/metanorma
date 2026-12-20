# frozen_string_literal: true

require "digest"
require "stringio"

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Serializes a SiteModel as PDF publications: one binary PDF per route
      # at the route's file path. The resolved PDF profile supplies the XSLT
      # stylesheet; compiled presentation XML sources are used when available
      # and otherwise the model's entry titles and content render through the
      # built-in pure-Ruby PDF renderer. Missing stylesheets or sources are
      # reported as warnings, renderer failures as errors.
      class PdfSerializer
        KIND = "pdf"
        MEDIA_TYPE = "application/pdf"
        FONT = "Helvetica"
        FONT_SIZE = 12
        LINE_HEIGHT = 16
        MARGIN = 72
        TOP = 720
        BOTTOM = 72

        # rubocop:disable-next Metrics/ParameterLists
        def initialize(model,
                       stylesheet: nil,
                       pdf_profile: nil,
                       presentation_xmls: nil,
                       presentation_sources: nil,
                       presentation_xml_sources: nil,
                       stylesheet_path: nil,
                       sources: nil,
                       source_roots: nil,
                       payload_roots: nil,
                       payloads: nil,
                       renderer: nil,
                       **options)
          @model = model
          @pdf_profile = pdf_profile
          @stylesheet = normalize_path(
            stylesheet || stylesheet_path || pdf_profile&.path,
          )
          @presentation_xmls = normalize_sources_map(
            presentation_xmls || presentation_sources ||
              presentation_xml_sources || sources ||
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
          @payloads = payloads || {}
          @renderer = renderer
          @options = options
        end

        attr_reader :model, :stylesheet, :pdf_profile

        def emit
          diagnostics = collect_diagnostics
          files = []
          unless diagnostics.any?(&:error?)
            files = emit_routes(diagnostics)
          end
          if diagnostics.any?(&:error?)
            return EmitResult.new(files: [], diagnostics: dedupe(diagnostics))
          end

          EmitResult.new(files: files, diagnostics: dedupe(diagnostics))
        end

        def write(destination)
          result = emit
          FileWriter.write(result.files, destination) if result.valid?
          result
        end

        # Presentation XML paths associated with a route's entries. Entry
        # payload references, ids and canonical identities are matched
        # (with any `#fragment` stripped) against compiled presentation XML
        # maps, source roots and payload roots (directories or files).
        def sources_for(route)
          paths = []
          @model.entries_for_route(route).each do |entry|
            source_keys(entry).each do |key|
              paths.concat(resolve_source_key(key))
            end
          end
          paths.uniq
        end

        private

        def collect_diagnostics
          diagnostics = Array(@model.diagnostics).dup
          if stylesheet_missing?
            diagnostics << warning(
              "missing_pdf_stylesheet",
              "PDF output has no resolved XSLT stylesheet",
              pdf_subject,
              {
                "profile" => @pdf_profile&.name.to_s,
                "stylesheet" => @stylesheet.to_s,
              },
            )
          end
          diagnostics.concat(route_path_diagnostics)
          dedupe(diagnostics)
        end

        def stylesheet_missing?
          @stylesheet.empty? || !File.file?(@stylesheet)
        end

        def pdf_subject
          @pdf_profile&.name.to_s.empty? ? "pdf" : @pdf_profile.name.to_s
        end

        def route_path_diagnostics
          Array(@model.routes).filter_map do |route|
            next if FileWriter.safe?(route.file_path.to_s)

            error(
              "invalid_route_file_path",
              "Route '#{route.path}' has unsafe file path " \
              "'#{route.file_path}'",
              route.path.to_s,
              {
                "path" => route.path.to_s,
                "file_path" => route.file_path.to_s,
              },
            )
          end
        end

        def emit_routes(diagnostics)
          Array(@model.routes).filter_map do |route|
            sources = sources_for(route)
            if sources.empty?
              diagnostics << missing_source_warning(route)
            end
            content = render_route(route, sources)
            RenderHelpers.file(route.file_path, content, MEDIA_TYPE) if content
          end
        rescue LoadError => e
          diagnostics << error(
            "pdf_renderer_unavailable",
            "Cannot render PDF output: #{e.message}",
            "pdf",
            { "error_class" => e.class.name, "message" => e.message },
          )
          []
        rescue StandardError => e
          diagnostics << error(
            "pdf_render_error",
            "Cannot render PDF output: #{e.class}: #{e.message}",
            "pdf",
            {
              "error_class" => e.class.name,
              "message" => e.message,
            },
          )
          []
        end

        def missing_source_warning(route)
          warning(
            "missing_pdf_source",
            "Route '#{route.path}' has no presentation XML source; " \
            "rendering from model entry titles and content",
            route.path.to_s,
            {
              "route" => route.path.to_s,
              "file_path" => route.file_path.to_s,
              "entry_ids" => Array(route.entry_ids),
            },
          )
        end

        def render_route(route, sources)
          if @renderer.is_a?(Proc)
            return @renderer.call(route: route, sources: sources,
                                  stylesheet: @stylesheet, model: @model)
          end

          require "pdfrb" # soft-require: LoadError-guarded optional integration
          document = Pdfrb::Document.new
          font = document.fonts.add(FONT)
          page = document.pages.add
          y = TOP
          route_lines(route, sources).each do |line|
            if y < BOTTOM
              page = document.pages.add
              y = TOP
            end
            page.canvas.text(line, at: [MARGIN, y], font: font,
                                   size: FONT_SIZE)
            y -= LINE_HEIGHT
          end
          io = StringIO.new("".b)
          document.write(nil, io: io)
          io.string
        rescue LoadError => e
          raise e
        rescue StandardError => e
          raise PdfRenderError.new(route, e)
        end

        def route_lines(route, sources)
          lines = []
          title = route.title.to_s.strip
          title = route.path.to_s.strip if title.empty?
          lines << sanitize(title) unless title.empty?
          @model.entries_for_route(route).each do |entry|
            heading = [entry.numbering, entry.title].map { |x| x.to_s.strip }
              .reject(&:empty?).join(" ")
            lines << sanitize(heading) unless heading.empty?
            text = entry_content_text(entry)
            next if text.empty?

            text.split(/\r?\n/).each do |part|
              part = part.strip
              lines << sanitize(part) unless part.empty?
            end
          end
          append_source_lines(lines, sources)
          lines
        end

        def append_source_lines(lines, sources)
          return if sources.empty?
          return if lines.length > 1

          lines << sanitize("Sources: #{sources.map { |path| File.basename(path.to_s) }.join(', ')}")
        end

        def entry_content_text(entry)
          content = entry.content
          return "" if content.nil?

          text = content.text.to_s.strip
          return text unless text.empty?

          content.html.to_s.gsub(/<[^>]+>/, " ").gsub(/\s+/, " ").strip
        end

        def sanitize(text)
          value = text.to_s.encode("UTF-8", invalid: :replace, undef: :replace)
          value.gsub(/[^\x20-\x7E]/, "?")
            .gsub(/[\r\n\t]/, " ")
        end

        def source_keys(entry)
          keys = []
          keys << entry.payload&.ref
          keys << entry.content&.source_ref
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
          path = normalize_path(value)
          return [] if path.empty?
          return [path] if File.file?(path)

          if File.directory?(path)
            found = Dir.glob(File.join(path, "*.presentation.xml"))
            found = Dir.glob(File.join(path, "*.xml")) if found.empty?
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
            source_map_keys(value).to_h do |key|
              [key, value]
            end
          end
        end

        def source_map_keys(item)
          path = normalize_path(item)
          return [] if path.empty?

          base = File.basename(path)
          keys = [path, base]
          keys << base.delete_suffix(".presentation.xml") if
            base.end_with?(".presentation.xml")
          keys.map { |key| strip_fragment(key) }.reject(&:empty?).uniq
        end

        def strip_fragment(value)
          value.to_s.split("#", 2).first.to_s.strip
        end

        def normalize_path(value)
          value.to_s.strip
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
            subject: subject.to_s, details: details
          )
        end

        def error(code, message, subject, details = {})
          Collection::Diagnostic.new(
            code: code, severity: "error", message: message,
            subject: subject.to_s, details: details
          )
        end

        # Wraps a renderer failure with the route context.
        class PdfRenderError < StandardError
          attr_reader :route

          def initialize(route, cause)
            @route = route
            super("Route '#{route.path}': #{cause.class}: #{cause.message}")
          end
        end
      end
    end
  end
end
