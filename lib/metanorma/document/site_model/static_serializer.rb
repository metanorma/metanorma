# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Serializes a SiteModel as a multipage static site: one pre-rendered
      # HTML document per route at the route's static file path, sharing
      # navigation, breadcrumb, link and asset data with the SPA bundle.
      # Also emits shared assets, sitemap, robots and the not-found page.
      class StaticSerializer
        KIND = "site-static"
        SHARED_STYLESHEET = "assets/site.css"
        MANIFEST_PATH = "asset-manifest.json"
        SITEMAP_PATH = "sitemap.xml"
        ROBOTS_PATH = "robots.txt"
        INDEX_PATH = "index.html"

        STYLESHEET = <<~CSS
          :root {
            color-scheme: light;
            --site-shell-accent: var(--site-accent, var(--site-shell-heading));
            --site-shell-accent-soft: var(--site-accent-soft, var(--site-shell-surface-alt));
            --site-shell-bg: #f6f8fa;
            --site-shell-surface: #ffffff;
            --site-shell-surface-alt: #f1f5f8;
            --site-shell-border: #dbe3ea;
            --site-shell-border-strong: #c2ceda;
            --site-shell-text: #24313f;
            --site-shell-heading: #101c2a;
            --site-shell-muted: #5c6b7b;
            --site-shell-radius: 12px;
            --site-shell-shadow: 0 1px 2px rgba(16, 24, 40, 0.05),
              0 10px 28px rgba(16, 24, 40, 0.06);
            --site-shell-max: 72rem;
          }
          *,
          *::before,
          *::after { box-sizing: border-box; }
          body {
            margin: 0;
            background: var(--site-shell-bg);
            color: var(--site-shell-text);
            font-family: var(--site-font-body, system-ui, sans-serif);
            font-size: 16px;
            line-height: 1.6;
            -webkit-font-smoothing: antialiased;
          }
          img, svg { max-width: 100%; }
          .skip-link {
            position: fixed;
            top: -100px;
            left: 0.75rem;
            z-index: 120;
            padding: 0.55rem 0.9rem;
            border-radius: 0 0 10px 10px;
            background: var(--site-shell-accent);
            color: #fff;
            font-size: 0.85rem;
            font-weight: 650;
            text-decoration: none;
            box-shadow: var(--site-shell-shadow);
          }
          .skip-link:focus { top: 0; }
          .site-header {
            position: sticky;
            top: 0;
            z-index: 40;
            display: flex;
            align-items: center;
            min-height: 4rem;
            padding: 0 1.25rem;
            background: rgba(255, 255, 255, 0.9);
            border-bottom: 1px solid var(--site-shell-border);
            backdrop-filter: saturate(180%) blur(12px);
          }
          .site-name {
            display: inline-flex;
            align-items: center;
            gap: 0.6rem;
            color: var(--site-shell-heading);
            font-size: 1.05rem;
            font-weight: 700;
            letter-spacing: -0.01em;
            text-decoration: none;
          }
          .site-name:hover { color: var(--site-shell-accent); }
          .site-logo {
            width: auto;
            height: 2rem;
            max-width: 11rem;
            object-fit: contain;
            display: block;
          }
          .site-layout {
            max-width: var(--site-shell-max);
            margin: 0 auto;
            display: grid;
            grid-template-columns: minmax(14rem, 19rem) minmax(0, 1fr);
            gap: 2rem;
            align-items: start;
            padding: 2rem 1.25rem 3.5rem;
          }
          .site-nav {
            position: sticky;
            top: 5.25rem;
            max-height: calc(100vh - 6.5rem);
            overflow: auto;
            padding: 0.75rem;
            background: var(--site-shell-surface);
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            box-shadow: 0 1px 2px rgba(16, 24, 40, 0.04);
            font-size: 0.875rem;
          }
          .site-nav > ul { margin: 0; padding: 0; }
          .site-nav ul {
            list-style: none;
            margin: 0;
            padding-left: 0.85rem;
          }
          .site-nav li { margin: 0.1rem 0; }
          .site-nav > ul > li > ul { border-left: 1px solid var(--site-shell-border); }
          .site-nav a {
            display: block;
            padding: 0.32rem 0.55rem;
            border-radius: 7px;
            color: var(--site-shell-text);
            line-height: 1.35;
            text-decoration: none;
            transition: background-color 0.12s ease, color 0.12s ease;
          }
          .site-nav a:hover {
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-accent);
          }
          .site-nav a[aria-current="page"] {
            background: var(--site-shell-accent-soft);
            color: var(--site-shell-accent);
            font-weight: 650;
          }
          main { min-width: 0; }
          .breadcrumb ol {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            gap: 0.4rem;
            margin: 0 0 1rem;
            padding: 0;
            list-style: none;
            color: var(--site-shell-muted);
            font-size: 0.82rem;
          }
          .breadcrumb li + li::before {
            content: "/";
            margin-right: 0.4rem;
            color: var(--site-shell-border-strong);
          }
          .site-entry {
            background: var(--site-shell-surface);
            border: 1px solid var(--site-shell-border);
            border-top: 3px solid var(--site-shell-accent);
            border-radius: 16px;
            box-shadow: var(--site-shell-shadow);
            padding: 2rem 2.25rem;
          }
          .entry-title {
            margin: 0 0 0.9rem;
            color: var(--site-shell-heading);
            font-size: clamp(1.55rem, 2.6vw, 2.1rem);
            font-weight: 750;
            line-height: 1.16;
            letter-spacing: -0.02em;
          }
          .entry-numbering {
            display: inline-flex;
            align-items: center;
            margin-right: 0.5rem;
            padding: 0.16rem 0.5rem;
            border-radius: 6px;
            background: var(--site-shell-accent-soft);
            color: var(--site-shell-accent);
            font-family: var(--site-font-mono, ui-monospace, monospace);
            font-size: 0.78rem;
            font-weight: 650;
            letter-spacing: 0.02em;
            vertical-align: 0.1em;
          }
          .entry-description {
            margin: -0.25rem 0 1.25rem;
            color: var(--site-shell-muted);
            font-size: 1.05rem;
          }
          .entry-content { margin-top: 1.5rem; }
          .entry-links {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(16rem, 1fr));
            gap: 0.65rem;
            margin: 1.5rem 0 0;
            padding: 0;
            list-style: none;
          }
          .entry-links li { margin: 0; }
          .entry-links a {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 0.75rem;
            padding: 0.8rem 0.95rem;
            border: 1px solid var(--site-shell-border);
            border-radius: 10px;
            background: var(--site-shell-surface);
            color: var(--site-shell-heading);
            font-size: 0.93rem;
            font-weight: 600;
            line-height: 1.35;
            text-decoration: none;
            transition: border-color 0.12s ease, background-color 0.12s ease,
              transform 0.12s ease;
          }
          .entry-links a::after {
            content: "\\2192";
            flex: none;
            color: var(--site-shell-accent);
            font-size: 0.95rem;
          }
          .entry-links a:hover {
            border-color: var(--site-shell-accent);
            background: var(--site-shell-surface-alt);
            transform: translateY(-1px);
          }
          .prev-next {
            display: flex;
            flex-wrap: wrap;
            justify-content: space-between;
            gap: 0.8rem;
            margin-top: 1.4rem;
          }
          .prev-next a {
            display: inline-flex;
            align-items: center;
            gap: 0.45rem;
            max-width: 48%;
            padding: 0.75rem 0.95rem;
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            background: var(--site-shell-surface);
            color: var(--site-shell-heading);
            font-size: 0.88rem;
            font-weight: 600;
            text-decoration: none;
            box-shadow: 0 1px 2px rgba(16, 24, 40, 0.04);
          }
          .prev-next a:hover { border-color: var(--site-shell-accent); }
          .prev-next a[rel="prev"]::before { content: "\\2190"; color: var(--site-shell-accent); }
          .prev-next a[rel="next"] { margin-left: auto; }
          .prev-next a[rel="next"]::after { content: "\\2192"; color: var(--site-shell-accent); }
          .site-footer {
            max-width: var(--site-shell-max);
            margin: 0 auto;
            padding: 1.25rem;
            border-top: 1px solid var(--site-shell-border);
            color: var(--site-shell-muted);
            font-size: 0.82rem;
          }
          .site-nav-panel {
            align-self: start;
            position: sticky;
            top: 5.25rem;
          }
          .site-nav-panel > summary {
            display: none;
          }
          .site-nav-panel > .site-nav {
            position: static;
            display: block;
            max-height: calc(100vh - 6.5rem);
            overflow: auto;
          }
          @media (max-width: 900px) {
            .site-nav-panel {
              position: static;
              top: auto;
            }
            .site-nav-panel > summary {
              display: flex;
              align-items: center;
              gap: 0.5rem;
              padding: 0.75rem 0.9rem;
              background: var(--site-shell-surface);
              border: 1px solid var(--site-shell-border);
              border-radius: var(--site-shell-radius);
              color: var(--site-shell-heading);
              cursor: pointer;
              font-weight: 650;
              list-style: none;
            }
            .site-nav-panel > summary::-webkit-details-marker { display: none; }
            .site-nav-panel > summary::before {
              content: "\\25B8";
              color: var(--site-shell-accent);
            }
            .site-nav-panel[open] > summary::before { content: "\\25BE"; }
            .site-nav-panel:not([open]) > .site-nav {
              display: none;
            }
            .site-nav-panel[open] > .site-nav {
              margin-top: 0.65rem;
            }

            .site-layout {
              grid-template-columns: minmax(0, 1fr);
              gap: 1rem;
              padding: 1rem 0.9rem 2.5rem;
            }
            .site-nav {
              position: static;
              max-height: none;
            }
            .site-entry { padding: 1.35rem 1.15rem; }
            .prev-next a { max-width: 100%; }
            .entry-links { grid-template-columns: minmax(0, 1fr); }
          }
        CSS

        def initialize(model,
                       runtime_schema_version: SiteBundle::SCHEMA_VERSION,
                       runtime_contract_version: SiteBundle::CONTRACT_VERSION,
                       asset_files: nil)
          @model = model
          @runtime_schema_version = runtime_schema_version
          @runtime_contract_version = runtime_contract_version
          @supplied_asset_inputs = asset_files || {}
        end

        def emit
          diagnostics = collect_diagnostics
          diagnostics.concat(route_path_diagnostics)
          if diagnostics.any?(&:error?)
            return EmitResult.new(files: [], diagnostics: diagnostics)
          end

          EmitResult.new(
            files: assemble_files(build_files),
            diagnostics: diagnostics,
          )
        end

        def write(destination)
          result = emit
          FileWriter.write(result.files, destination) if result.valid?
          result
        end

        private

        # -- diagnostics -------------------------------------------------

        def collect_diagnostics
          diagnostics = (@model.diagnostics || []).map { |finding| finding }
          @model.consistency_diagnostics.each do |finding|
            diagnostics << finding
          end
          compatibility = @model.compatibility_report(
            runtime_contract_version: @runtime_contract_version,
            runtime_schema_version: @runtime_schema_version,
          )
          compatibility.diagnostics.each do |finding|
            diagnostics << convert_diagnostic(finding)
          end
          diagnostics.concat(asset_diagnostics)
          dedupe_diagnostics(diagnostics)
        end

        def asset_diagnostics
          diagnostics = []
          emitted = emitted_asset_paths
          (@model.assets || []).each do |asset|
            next if emitted.include?(asset.path)

            diagnostics << asset_diagnostic(
              "missing_asset_file",
              "Asset '#{asset.path}' is not emitted by site-static; " \
              "supply it as an asset file",
              asset.path,
            )
          end
          @supplied_asset_inputs.each_key do |path|
            relative = path.to_s.sub(%r{\A/+}, "")
            next if FileWriter.safe?(relative)

            diagnostics << asset_diagnostic(
              "invalid_asset_path",
              "Asset path '#{path}' is not a safe relative path",
              path.to_s,
            )
          end
          diagnostics
        end

        def emitted_asset_paths
          paths = supplied_asset_files.map(&:path)
          paths.concat(profile_asset_files.map(&:path))
          paths << SHARED_STYLESHEET
          paths
        end

        def asset_diagnostic(code, message, subject)
          Collection::Diagnostic.new(
            code: code,
            severity: "warning",
            message: message,
            subject: subject.to_s,
            details: { "path" => subject.to_s },
          )
        end

        def route_path_diagnostics
          (@model.routes || []).filter_map do |route|
            next if FileWriter.safe?(route.file_path.to_s)

            Collection::Diagnostic.new(
              code: "invalid_route_file_path",
              severity: "error",
              message: "Route '#{route.path}' has unsafe file path " \
                       "'#{route.file_path}'",
              subject: route.path.to_s,
              details: { "path" => route.path.to_s,
                         "file_path" => route.file_path.to_s },
            )
          end
        end

        def convert_diagnostic(finding)
          Collection::Diagnostic.new(
            code: finding.code,
            severity: finding.severity,
            message: finding.message,
            subject: finding.field.to_s,
            details: {
              "field" => finding.field.to_s,
              "expected" => finding.expected,
              "actual" => finding.actual,
            },
          )
        end

        def dedupe_diagnostics(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |finding, result|
            key = [finding.code, finding.subject, finding.message]
            next if seen[key]

            seen[key] = true
            result << finding
          end
        end

        # -- emitted files -----------------------------------------------

        def build_files
          files = (@model.routes || []).map do |route|
            RenderHelpers.file(route.file_path, render_route(route),
                               "text/html")
          end
          files.concat(asset_files)
          files << RenderHelpers.file(SITEMAP_PATH,
                                      RenderHelpers.sitemap_xml(@model),
                                      "application/xml")
          files << RenderHelpers.file(ROBOTS_PATH,
                                      RenderHelpers.robots_txt(@model),
                                      "text/plain")
          files << RenderHelpers.file(MANIFEST_PATH, manifest_json,
                                      "application/json")
          files << not_found_file
          files << index_redirect_file if index_redirect_file?
          files
        end

        def index_redirect_file?
          meta = @model.metadata
          return false if meta.nil? || meta.start_route.to_s.empty?
          return false if (@model.routes || []).any? do |route|
            route.file_path.to_s == INDEX_PATH
          end

          true
        end

        def index_redirect_file
          meta = @model.metadata
          target = start_route_file(meta.start_route.to_s)
          title = meta.title.to_s.empty? ? "Home" : meta.title
          html = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta.language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\">",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta http-equiv=\"refresh\" " \
            "content=\"0; url=#{esc(target)}\">",
            "  <link rel=\"canonical\" " \
            "href=\"#{esc(meta.start_route.to_s)}\">",
            "  <title>#{esc(title)}</title>",
            "</head>",
            "<body>",
            "  <p><a href=\"#{esc(target)}\">#{esc(title)}</a></p>",
            "</body>",
            "</html>",
          ].join("\n")
          RenderHelpers.file(INDEX_PATH, "#{html}\n", "text/html")
        end

        def start_route_file(start_route)
          route = (@model.routes || []).find do |item|
            item.path.to_s == start_route
          end
          return route.file_path.to_s if route && !route.file_path.to_s.empty?

          base_path = @model.metadata&.base_path.to_s
          relative = if !base_path.empty? &&
                        start_route.start_with?("#{base_path}/")
                       start_route.delete_prefix("#{base_path}/")
                     else
                       start_route
                     end
          relative.sub(%r{\A/+}, "")
        end

        def assemble_files(files)
          seen = {}
          files.each_with_object([]) do |file, result|
            next if seen[file.path]

            seen[file.path] = true
            result << file
          end
        end

        def asset_files
          @asset_files ||= begin
            files = [RenderHelpers.file(SHARED_STYLESHEET,
                                        stylesheet_content, "text/css")]
            supplied_asset_files.each do |file|
              files << file
            end
            files.concat(profile_asset_files)
            files
          end
        end

        def profile_asset_files
          @profile_asset_files ||= (@model.profile_assets || []).map do |asset|
            RenderHelpers.file(asset.path, asset.content, asset.media_type)
          end
        end

        def stylesheet_content
          @stylesheet_content ||= [STYLESHEET, theme_stylesheet,
                                   engine_stylesheet].compact.join("\n")
        end

        def theme_stylesheet
          return nil if @model.theme_tokens.nil?

          RenderHelpers.theme_stylesheet(
            @model.theme_tokens,
            accessibility: @model.site_profile&.accessibility,
          )
        end

        def engine_stylesheet
          return nil unless @model.view_entries.any? do |entry|
            entry.content && !entry.content.empty?
          end

          Metanorma::Html::AssetPipeline.new.compile_css
        rescue LoadError, StandardError
          nil
        end

        def supplied_asset_files
          @supplied_asset_files ||= @supplied_asset_inputs.filter_map do |path, content|
            relative = path.to_s.sub(%r{\A/+}, "")
            next unless FileWriter.safe?(relative)

            RenderHelpers.file(relative, content.to_s)
          end
        end

        def manifest_json
          AssetManifest.new(assets: manifest_assets).to_json
        end

        def manifest_assets
          seen = {}
          assets = []
          (@model.assets || []).each do |asset|
            next if seen[asset.path]

            seen[asset.path] = true
            assets << asset
          end
          shared_css_ref = SiteBundle::AssetRef.new(
            path: SHARED_STYLESHEET,
            kind: "stylesheet",
            media_type: "text/css",
            checksum: RenderHelpers.checksum(stylesheet_content),
            size: stylesheet_content.bytesize,
          )
          assets << shared_css_ref unless seen[SHARED_STYLESHEET]
          seen[SHARED_STYLESHEET] = true
          supplied_asset_files.each do |file|
            next if seen[file.path]

            seen[file.path] = true
            media_type = file.media_type
            assets << SiteBundle::AssetRef.new(
              path: file.path,
              kind: RenderHelpers.asset_kind(file.path, media_type),
              media_type: media_type,
              checksum: file.checksum,
              size: file.content.bytesize,
            )
          end
          assets
        end

        # -- page rendering ----------------------------------------------

        def render_route(route)
          entries = @model.entries_for_route(route)
          primary = entries.first
          meta = @model.metadata || Metadata.new
          title = primary&.title || route.title || route.path
          language = route.locale.to_s.empty? ? meta.language : route.locale
          lines = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\">",
            render_head(route, primary, meta, title),
            "<body>",
            "  <a class=\"skip-link\" href=\"#main-content\">" \
            "#{esc(profile_label(:skip_to_content, 'Skip to main content'))}" \
            "</a>",
            render_header(meta),
            "<div class=\"site-layout\">",
            render_navigation(route),
            "  <main id=\"main-content\" tabindex=\"-1\">",
            render_breadcrumb(primary, route),
          ]
          lines << render_entries(entries)
          lines << prev_next(route)
          lines.push(
            "  </main>",
            "</div>",
            render_footer(meta),
            "    <script>(function(){try{if(window.matchMedia&&" \
            "window.matchMedia('(max-width: 900px)').matches){" \
            "document.querySelectorAll('details.site-nav-panel').forEach(" \
            "function(el){el.removeAttribute('open');});}}catch(e){}})();" \
            "</script>",
            "</body>",
            "</html>",
          )
          "#{lines.join("\n")}\n"
        end

        def render_head(route, primary, meta, title)
          document_title = page_title(title, meta)
          lines = [
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta name=\"viewport\" " \
            "content=\"width=device-width, initial-scale=1\">",
            "  <title>#{esc(document_title)}</title>",
          ]
          lines.concat(meta_lines(route, primary, meta))
          lines << "  <link rel=\"stylesheet\" " \
                   "href=\"#{esc(meta.href_for(SHARED_STYLESHEET))}\">"
          lines.concat(theme_link_lines(meta))
          lines.concat(structured_data_lines(route, primary, meta, title))
          lines << "</head>"
          lines.join("\n")
        end

        def meta_lines(route, primary, meta)
          lines = []
          description = primary&.description || meta.description
          if description.to_s != ""
            lines << "  <meta name=\"description\" " \
                     "content=\"#{esc(description)}\">"
          end
          if Array(meta.keywords).any?
            lines << "  <meta name=\"keywords\" " \
                     "content=\"#{esc(meta.keywords.join(', '))}\">"
          end
          if route.canonical_url.to_s != ""
            lines << "  <link rel=\"canonical\" " \
                     "href=\"#{esc(route.canonical_url)}\">"
          end
          Array(route.alternates).each do |alternate|
            lines << "  <link rel=\"alternate\" " \
                     "hreflang=\"#{esc(alternate.hreflang)}\" " \
                     "href=\"#{esc(alternate.href || alternate.path)}\">"
          end
          lines.concat(social_meta_lines(meta))
          lines
        end

        def theme_link_lines(meta)
          tokens = @model.theme_tokens
          return [] if tokens.nil?

          lines = []
          font_url = tokens.font_url.to_s.strip
          if font_url.match?(%r{\Ahttps?://}i)
            lines << "  <link rel=\"stylesheet\" " \
                     "href=\"#{esc(font_url)}\">"
          end
          unless tokens.stylesheet.to_s.empty?
            href = meta.href_for(tokens.stylesheet)
            lines << "  <link rel=\"stylesheet\" href=\"#{esc(href)}\">"
          end
          lines
        end

        def social_meta_lines(meta)
          profile = @model.site_profile
          return [] if profile.nil?

          social = profile.metadata&.social
          return [] if social.nil?

          lines = []
          unless social.open_graph_type.to_s.empty?
            lines << meta_property("og:type", social.open_graph_type)
          end
          unless meta.title.to_s.empty?
            lines << meta_property("og:title", meta.title)
          end
          unless meta.site_name.to_s.empty?
            lines << meta_property("og:site_name", meta.site_name)
          end
          image = profile_asset_href(meta, social.image)
          if image
            lines << meta_property("og:image", image)
            unless social.image_alt.to_s.empty?
              lines << meta_property("og:image:alt", social.image_alt)
            end
          end
          unless social.twitter_card.to_s.empty?
            lines << "  <meta name=\"twitter:card\" " \
                     "content=\"#{esc(social.twitter_card)}\">"
          end
          lines
        end

        def meta_property(property, content)
          "  <meta property=\"#{esc(property)}\" " \
            "content=\"#{esc(content)}\">"
        end

        def profile_asset_href(meta, reference)
          text = reference.to_s.strip
          return nil if text.empty?
          return text if text.match?(%r{\Ahttps?://}i)

          asset = (@model.profile_assets || []).find do |item|
            item.source_ref == text
          end
          asset ? meta.href_for(asset.path) : nil
        end

        def profile_label(name, fallback)
          labels = @model.site_profile&.labels
          value = labels ? labels.public_send(name).to_s : ""
          value.empty? ? fallback : value
        end

        def structured_data_lines(route, primary, meta, title)
          lines = []
          json_ld = structured_data_json
          if json_ld
            lines << "  <script type=\"application/ld+json\">" \
                     "#{json_ld}</script>"
          end
          page_ld = page_structured_data_json(route, primary, meta, title)
          if page_ld && page_ld != json_ld
            lines << "  <script type=\"application/ld+json\">" \
                     "#{page_ld}</script>"
          end
          lines
        end

        def page_title(title, meta)
          site_title = meta.title.to_s
          if site_title.empty? || site_title == title
            title.to_s
          else
            "#{title} — #{site_title}"
          end
        end

        def structured_data_json
          data = @model.structured_data
          return nil if data.nil?

          data.to_json.gsub("</", "<\\/")
        end

        def page_structured_data_json(route, primary, meta, title)
          data = StructuredData.new(
            context: @model.structured_data&.context || "https://schema.org",
            schema_type: "WebPage",
            name: title.to_s,
            url: route.canonical_url.to_s.empty? ? route.path : route.canonical_url,
            description: primary&.description || meta.description,
            in_language: route.locale.to_s.empty? ? meta.language : route.locale,
            keywords: meta.keywords || [],
          )
          data.to_json.gsub("</", "<\\/")
        end

        def render_header(meta)
          start = meta.start_route || "/"
          logo = header_logo(meta)
          name = header_name(meta)
          [
            "  <header class=\"site-header\">",
            "    <a class=\"site-name\" href=\"#{esc(start)}\">" \
            "#{logo}#{esc(name)}</a>",
            "  </header>",
          ].join("\n")
        end

        def header_name(meta)
          brand = @model.site_profile&.brand
          label = meta.site_name.to_s
          label = brand&.home_label.to_s if label.empty?
          label = meta.title.to_s if label.empty?
          label
        end

        def header_logo(meta)
          tokens = @model.theme_tokens
          return "" if tokens.nil? || tokens.logo.to_s.empty?

          path = meta.href_for(tokens.logo)
          "<img class=\"site-logo\" src=\"#{esc(path)}\" " \
            "alt=\"#{esc(tokens.logo_alt)}\">"
        end

        def render_footer(meta)
          text = meta.site_name || meta.title
          "  <footer class=\"site-footer\"><p>#{esc(text)}</p></footer>"
        end

        def render_navigation(route)
          trees = navigation_trees_for(route)
          return "" if trees.empty?

          trees.map do |tree|
            label = tree.title.to_s.empty? ? "Primary" : tree.title
            summary = profile_label(:contents, "Contents")
            lines = [
              "<details class=\"site-nav-panel\" open>",
              "  <summary class=\"site-nav-summary\">#{esc(summary)}</summary>",
              "  <nav class=\"site-nav\" data-nav-id=\"#{esc(tree.id)}\" " \
              "aria-label=\"#{esc(label)}\">",
              navigation_list(tree.entries, route.path),
              "  </nav>",
              "</details>",
            ]
            lines.join("\n")
          end.join("\n")
        end

        def navigation_trees_for(route)
          trees = @model.navigation || []
          return [] if trees.empty?

          route_variant = route.respond_to?(:variant) ? route.variant.to_s : ""
          unless route_variant.empty?
            matching = trees.select do |tree|
              tree.variant.to_s == route_variant
            end
            return matching unless matching.empty?
          end
          ungrouped = trees.select { |tree| tree.variant.to_s.empty? }
          ungrouped.empty? ? [trees.first] : ungrouped
        end

        def navigation_list(entries, current_route)
          items = Array(entries).map do |entry|
            link = navigation_link(entry, current_route)
            children = Array(entry.children)
            children_html = if children.empty?
                              ""
                            else
                              "\n#{navigation_list(children, current_route)}"
                            end
            "<li>#{link}#{children_html}</li>"
          end
          "<ul>#{items.join}</ul>"
        end

        def navigation_link(entry, current_route)
          label = esc(entry.label || entry.title)
          route = entry.route.to_s
          return "<span>#{label}</span>" if route.empty?

          current = route == current_route.to_s
          attribute = current ? ' aria-current="page"' : ""
          "<a href=\"#{esc(route)}\"#{attribute}>#{label}</a>"
        end

        def render_breadcrumb(primary, route)
          crumbs = primary&.breadcrumb || []
          return "" if crumbs.empty?

          items = crumbs.map do |crumb|
            label = esc(crumb.title)
            if crumb.route.to_s != "" && crumb.route != route.path
              "<li><a href=\"#{esc(crumb.route)}\">#{label}</a></li>"
            elsif crumb.route == route.path
              "<li><span aria-current=\"page\">#{label}</span></li>"
            else
              "<li><span>#{label}</span></li>"
            end
          end
          "<nav class=\"breadcrumb\" aria-label=\"Breadcrumb\">" \
            "<ol>#{items.join}</ol></nav>"
        end

        def render_entries(entries)
          entries.each_with_index.map do |entry, index|
            render_entry(entry, index)
          end.join("\n")
        end

        def render_entry(entry, index)
          heading = index.zero? ? "h1" : "h2"
          anchor = entry.anchor.to_s.empty? ? "entry-#{entry.id}" : entry.anchor
          numbering = if entry.numbering.to_s.empty?
                        ""
                      else
                        "<span class=\"entry-numbering\">" \
                          "#{esc(entry.numbering)}</span> "
                      end
          description = if entry.description.to_s.empty?
                          ""
                        else
                          "<p class=\"entry-description\">" \
                            "#{esc(entry.description)}</p>"
                        end
          content = render_entry_content(entry)
          links = render_links(entry)
          [
            "<article class=\"site-entry\" id=\"#{esc(anchor)}\" " \
            "data-entry-id=\"#{esc(entry.id)}\" " \
            "data-entry-kind=\"#{esc(entry.node_type)}\" " \
            "data-entry-route=\"#{esc(entry.route)}\">",
            "  <#{heading} class=\"entry-title\">#{numbering}" \
            "#{esc(entry.title)}</#{heading}>",
            description,
            content,
            links,
            "</article>",
          ].reject(&:empty?).join("\n")
        end

        def render_entry_content(entry)
          return "" if entry.content.nil? || entry.content.html.to_s.empty?

          "  <div class=\"entry-content\" data-entry-content=\"html\">" \
            "#{entry.content.html}</div>"
        end

        def render_links(entry)
          routed = Array(entry.links).reject do |link|
            link.route.to_s == ""
          end
          return "" if routed.empty?

          items = routed.map do |link|
            "<li><a href=\"#{esc(link.route)}\" " \
              "data-link-type=\"#{esc(link.type)}\" " \
              "data-link-target=\"#{esc(link.target)}\">" \
              "#{esc(link.title)}</a></li>"
          end
          "<ul class=\"entry-links\">#{items.join}</ul>"
        end

        def prev_next(route)
          routes = @model.routes || []
          index = routes.index { |item| item.path == route.path }
          return "" if index.nil?

          previous_route = index.positive? ? routes[index - 1] : nil
          next_route = index < routes.length - 1 ? routes[index + 1] : nil
          return "" if previous_route.nil? && next_route.nil?

          parts = []
          if previous_route
            parts << "<a rel=\"prev\" href=\"#{esc(previous_route.path)}\">" \
                     "#{esc(previous_route.title || previous_route.path)}</a>"
          end
          if next_route
            parts << "<a rel=\"next\" href=\"#{esc(next_route.path)}\">" \
                     "#{esc(next_route.title || next_route.path)}</a>"
          end
          "<nav class=\"prev-next\" aria-label=\"Previous and next\">" \
            "#{parts.join}</nav>"
        end

        def not_found_file
          not_found = @model.not_found || NotFound.new(
            route: "/404.html", file_path: "404.html", title: "Not found",
          )
          meta = @model.metadata || Metadata.new
          title = profile_label(:not_found, not_found.title)
          lines = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta.language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\">",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta name=\"viewport\" " \
            "content=\"width=device-width, initial-scale=1\">",
            "  <title>#{esc(title)}</title>",
            "  <link rel=\"stylesheet\" " \
            "href=\"#{esc(meta.href_for(SHARED_STYLESHEET))}\">",
          ]
          lines.concat(theme_link_lines(meta))
          lines.push(
            "</head>",
            "<body>",
            "  <main id=\"main-content\" class=\"not-found\" tabindex=\"-1\">",
            "    <h1>#{esc(title)}</h1>",
          )
          if not_found.description.to_s != ""
            lines << "    <p>#{esc(not_found.description)}</p>"
          end
          start = meta.start_route || "/"
          lines.push(
            "    <p><a href=\"#{esc(start)}\">" \
            "#{esc(meta.site_name || meta.title || 'Home')}</a></p>",
            "  </main>",
            "</body>",
            "</html>",
          )
          RenderHelpers.file(not_found.file_path || "404.html",
                             "#{lines.join("\n")}\n", "text/html")
        end

        def esc(text)
          RenderHelpers.escape(text)
        end
      end
    end
  end
end
