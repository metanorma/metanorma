# frozen_string_literal: true

require "pathname"

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Serializes a SiteModel as a static SPA bundle: a versioned SiteBundle
      # JSON, an app shell, lazy route data chunks, the static asset manifest
      # (copying built frontend assets when available), sitemap, robots and a
      # static-host fallback page. No backend is required.
      class SpaSerializer
        KIND = "site-spa"
        BUNDLE_PATH = "site-bundle.json"
        SHELL_PATH = "index.html"
        FALLBACK_PATH = "404.html"
        MANIFEST_PATH = "asset-manifest.json"
        SITEMAP_PATH = "sitemap.xml"
        ROBOTS_PATH = "robots.txt"
        HOST_FALLBACK_PATH = "host-fallback.json"
        REDIRECTS_PATH = "_redirects"
        APP_SCRIPT_PATH = "assets/app.iife.js"
        APP_STYLESHEET_PATH = "assets/app.css"
        THEME_STYLESHEET_PATH = "assets/theme.css"
        ENGINE_STYLESHEET_PATH = "assets/engine.css"
        CONTENT_SCRIPT_PATH = "assets/site-content.js"
        def initialize(model,
                       runtime_schema_version: SiteBundle::SCHEMA_VERSION,
                       runtime_contract_version: SiteBundle::CONTRACT_VERSION,
                       frontend_dist: nil, asset_files: nil)
          @model = model
          @runtime_schema_version = runtime_schema_version
          @runtime_contract_version = runtime_contract_version
          @frontend_dist = frontend_dist
          @asset_files = asset_files || {}
        end

        def bundle
          @bundle ||= build_bundle
        end

        def emit
          diagnostics = collect_diagnostics
          computed = bundle
          if diagnostics.any?(&:error?)
            return EmitResult.new(files: [], diagnostics: diagnostics)
          end

          EmitResult.new(
            files: assemble_files(build_files(computed)),
            diagnostics: diagnostics,
            bundle: computed,
          )
        end

        def write(destination)
          result = emit
          FileWriter.write(result.files, destination) if result.valid?
          result
        end

        private

        def build_bundle
          SiteBundle.new(
            schema_version: @model.schema_version ||
              SiteBundle::SCHEMA_VERSION,
            contract_version: @model.contract_version ||
              SiteBundle::CONTRACT_VERSION,
            metadata: bundle_metadata,
            routes: (@model.routes || []).map { |route| bundle_route(route) },
            view_entries: (@model.view_entries || []).map do |entry|
              bundle_view_entry(entry)
            end,
            navigation: @model.navigation || [],
            variants: @model.variants || [],
            locale_variants: @model.locale_variants,
            search: @model.search,
            theme: @model.theme,
            theme_tokens: @model.theme_tokens,
            site_profile: @model.site_profile,
            profiles: @model.profiles || [],
            assets: bundle_assets,
            redirects: @model.redirects || [],
          )
        end

        def bundle_metadata
          meta = @model.metadata
          return nil if meta.nil?

          SiteBundle::SiteMetadata.new(
            title: meta.title,
            description: meta.description,
            site_name: meta.site_name,
            language: meta.language,
            direction: meta.direction,
            base_url: meta.base_url,
            start_route: meta.start_route,
            keywords: meta.keywords || [],
          )
        end

        def bundle_route(route)
          SiteBundle::Route.new(
            path: route.path,
            title: route.title,
            kind: route.kind,
            entry_id: route.primary_entry_id,
            variant: route.variant,
            locale: route.locale,
            edition: route.edition,
            data_chunk: route.data_chunk,
            canonical: route.canonical,
            aliases: route.aliases || [],
            hreflang: route.hreflang,
            html_dir: route.html_dir,
            writing_mode: route.writing_mode,
            alternates: bundle_alternates(route.alternates),
            variant_route: route.variant_route,
          )
        end

        def bundle_view_entry(entry)
          SiteBundle::ViewEntry.new(
            id: entry.id,
            route: entry.route,
            title: entry.title,
            node_type: entry.node_type,
            variant: entry.variant,
            locale: entry.locale,
            edition: entry.edition,
            parent_id: entry.parent_id,
            ancestors: entry.ancestors || [],
            hreflang: entry.hreflang,
            html_dir: entry.html_dir,
            writing_mode: entry.writing_mode,
            alternates: bundle_alternates(entry.alternates),
            variant_route: entry.variant_route,
          )
        end

        def bundle_alternates(alternates)
          Array(alternates).map do |alternate|
            SiteBundle::Alternate.new(
              hreflang: alternate.hreflang,
              path: alternate.path,
              href: alternate.href,
              locale: alternate.locale,
            )
          end
        end

        def bundle_assets
          seen = {}
          (@model.assets + shell_asset_refs + chunk_asset_refs +
            content_asset_refs)
            .each_with_object([]) do |asset, refs|
              next if seen[asset.path]

              seen[asset.path] = true
              refs << asset
            end
        end

        def content_asset_refs
          asset_content_files.map do |file|
            SiteBundle::AssetRef.new(
              path: file.path,
              kind: RenderHelpers.asset_kind(file.path, file.media_type),
              media_type: file.media_type,
              checksum: file.checksum,
              size: file.content.bytesize,
            )
          end
        end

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
          diagnostics.concat(frontend_dist_diagnostics)
          diagnostics.concat(asset_diagnostics)
          dedupe_diagnostics(diagnostics)
        end

        def frontend_dist_diagnostics
          return [] if @frontend_dist.nil?

          path = @frontend_dist.to_s
          return [] if path.empty? || File.directory?(path)

          [Collection::Diagnostic.new(
            code: "frontend_dist_missing",
            severity: "warning",
            message: "Frontend dist directory '#{path}' was not found; " \
                     "using the deterministic static shell",
            subject: path,
            details: { "path" => path },
          )]
        end

        def asset_diagnostics
          diagnostics = []
          emitted = emitted_asset_paths
          (@model.assets || []).each do |asset|
            next if emitted.include?(asset.path)

            diagnostics << asset_diagnostic(
              "missing_asset_file",
              "Asset '#{asset.path}' is not emitted by site-spa; " \
              "supply it as an asset file",
              asset.path,
            )
          end
          @asset_files.each_key do |path|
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
          (asset_content_files + chunk_files).map(&:path)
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

        def build_files(bundle)
          files = [
            RenderHelpers.file(BUNDLE_PATH, bundle.to_json, "application/json"),
            RenderHelpers.file(SHELL_PATH, render_shell, "text/html"),
            RenderHelpers.file(FALLBACK_PATH, render_shell, "text/html"),
            RenderHelpers.file(SITEMAP_PATH,
                               RenderHelpers.sitemap_xml(@model),
                               "application/xml"),
            RenderHelpers.file(ROBOTS_PATH,
                               RenderHelpers.robots_txt(@model),
                               "text/plain"),
            RenderHelpers.file(MANIFEST_PATH, manifest_json,
                               "application/json"),
            RenderHelpers.file(HOST_FALLBACK_PATH, host_fallback.to_json,
                               "application/json"),
            RenderHelpers.file(REDIRECTS_PATH, redirects_text, "text/plain"),
          ]
          files.concat(chunk_files)
          files.concat(asset_content_files)
          files
        end

        def host_fallback
          @host_fallback ||= begin
            meta = @model.metadata || Metadata.new
            base = meta.base_path.to_s.sub(%r{/+\z}, "")
            from = base.empty? ? "/*" : "#{base}/*"
            HostFallback.new(
              fallback_file: SHELL_PATH,
              not_found_file: FALLBACK_PATH,
              start_route: meta.start_route,
              base_path: meta.base_path,
              rewrites: [
                HostFallbackRewrite.new(
                  from: from,
                  to: meta.href_for(SHELL_PATH),
                  status: 200,
                ),
              ],
            )
          end
        end

        def redirects_text
          lines = host_fallback.rewrites.map do |rewrite|
            "#{rewrite.from} #{rewrite.to} #{rewrite.status}"
          end
          lines.concat(locale_selector_redirects)
          "#{lines.join("\n")}\n"
        end

        # M4 symbolic selector routes (latest / latest-prerelease) emitted as
        # static-host redirects to their concrete variant route.
        def locale_selector_redirects
          routing = @model.locale_variants&.routing
          return [] if routing.nil?

          meta = @model.metadata || Metadata.new
          Array(routing.selectors).filter_map do |selector|
            from = locale_variant_url(meta, selector.path)
            target = locale_variant_url(meta, selector.target_path)
            next if from.empty? || target.empty? || from == target

            "#{from} #{target} 301"
          end
        end

        def locale_variant_url(meta, value)
          raw = value.to_s.strip
          return "" if raw.empty?

          base_path = meta.base_path.to_s.sub(%r{/+\z}, "")
          if raw.start_with?("/")
            return raw if base_path.empty? || raw == base_path ||
              raw.start_with?("#{base_path}/")

            return "#{base_path}#{raw}"
          end
          base_path.empty? ? "/#{raw}" : "#{base_path}/#{raw}"
        end

        def manifest_json
          AssetManifest.new(assets: bundle_assets).to_json
        end

        def assemble_files(files)
          seen = {}
          files.each_with_object([]) do |file, result|
            next if seen[file.path]

            seen[file.path] = true
            result << file
          end
        end

        def render_shell
          meta = @model.metadata || Metadata.new
          start = meta.start_route || "/"
          bundle_href = meta.href_for(BUNDLE_PATH)
          lines = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta.language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\">",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta name=\"viewport\" " \
            "content=\"width=device-width, initial-scale=1, " \
            "viewport-fit=cover\">",
            "  <meta name=\"generator\" content=\"Metanorma\">",
            "  <title>#{esc(meta.title)}</title>",
          ]
          if meta.description.to_s != ""
            lines << "  <meta name=\"description\" " \
                     "content=\"#{esc(meta.description)}\">"
          end
          lines.concat(shell_meta_lines(meta))
          lines << "  <meta name=\"metanorma-host-fallback\" " \
                   "content=\"#{esc(meta.href_for(SHELL_PATH))}\">"
          lines << "  <meta name=\"color-scheme\" content=\"light dark\">"
          theme_color = RenderHelpers.profile_palette(@model.site_profile,
                                                      @model.theme_tokens)[:primary]
          if theme_color.to_s != ""
            lines << "  <meta name=\"theme-color\" content=\"#{esc(theme_color)}\">"
          end
          lines << "  <script>#{RenderHelpers.theme_bootstrap(@model)}</script>"
          label = RenderHelpers.profile_label(@model.site_profile,
                                              :skip_to_content, "Skip to main content")
          profile_style = profile_style_block
          lines << "  #{profile_style}" unless profile_style.empty?
          lines << "  <link rel=\"preload\" as=\"fetch\" " \
                   "href=\"#{esc(bundle_href)}\" crossorigin>"
          lines << "  <link rel=\"stylesheet\" " \
                   "href=\"#{esc(meta.href_for(app_stylesheet_path))}\">"
          lines.concat(theme_link_lines(meta))
          lines.push(
            "</head>",
            "<body>",
            "  <a class=\"skip-link\" href=\"#main-content\">" \
            "#{esc(label)}</a>",
            "  <div id=\"metanorma-app\" " \
            "data-bundle=\"#{esc(bundle_href)}\" " \
            "data-start-route=\"#{esc(start)}\" " \
            "data-base-path=\"#{esc(meta.base_path)}\" " \
            "data-fallback=\"#{esc(meta.href_for(SHELL_PATH))}\" " \
            "data-contract-version=\"#{esc(CONTRACT_VERSION)}\" " \
            "data-schema-version=\"#{esc(SCHEMA_VERSION)}\"></div>",
            "  <div id=\"route-announcer\" class=\"sr-only\" " \
            "aria-live=\"polite\" role=\"status\"></div>",
            "  <noscript><p><a href=\"#{esc(start)}\">" \
            "#{esc(meta.title)}</a></p></noscript>",
            "  <script src=\"#{esc(meta.href_for(CONTENT_SCRIPT_PATH))}\" " \
            "defer></script>",
            "  <script src=\"#{esc(meta.href_for(app_script_path))}\" " \
            "defer></script>",
            "</body>",
            "</html>",
          )
          "#{lines.join("\n")}\n"
        end

        def shell_meta_lines(meta)
          lines = []
          if Array(meta.keywords).any?
            lines << "  <meta name=\"keywords\" " \
                     "content=\"#{esc(meta.keywords.join(', '))}\">"
          end
          lines.concat(shell_social_lines(meta))
          json_ld = @model.structured_data
          if json_ld
            json = json_ld.to_json.gsub("</", "<\\/")
            lines << "  <script type=\"application/ld+json\">#{json}</script>"
          end
          lines
        end

        def shell_social_lines(meta)
          social = @model.site_profile&.metadata&.social
          lines = []
          unless meta.base_url.to_s.empty?
            lines << "  <meta property=\"og:url\" " \
                     "content=\"#{esc(meta.base_url)}\">"
          end
          lines << "  <meta property=\"og:type\" " \
                   "content=\"#{esc(social&.open_graph_type || 'website')}\">"
          if meta.title.to_s != ""
            lines << "  <meta property=\"og:title\" " \
                     "content=\"#{esc(meta.title)}\">"
          end
          if meta.site_name.to_s != ""
            lines << "  <meta property=\"og:site_name\" " \
                     "content=\"#{esc(meta.site_name)}\">"
          end
          if meta.description.to_s != ""
            lines << "  <meta property=\"og:description\" " \
                     "content=\"#{esc(meta.description)}\">"
          end
          lines.concat(shell_image_lines(meta, social))
          if social&.twitter_card.to_s != ""
            lines << "  <meta name=\"twitter:card\" " \
                     "content=\"#{esc(social.twitter_card)}\">"
          end
          lines
        end

        def shell_image_lines(meta, social)
          image = profile_asset_href(meta, social&.image)
          return [] unless image

          lines = ["  <meta property=\"og:image\" " \
                   "content=\"#{esc(image)}\">"]
          if social&.image_alt.to_s != ""
            lines << "  <meta property=\"og:image:alt\" " \
                     "content=\"#{esc(social.image_alt)}\">"
          end
          lines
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

        def esc(text)
          RenderHelpers.escape(text)
        end

        # -- route chunks ------------------------------------------------

        def chunk_files
          @chunk_files ||= (@model.routes || []).filter_map do |route|
            next if route.data_chunk.to_s.empty?

            entries = @model.entries_for_route(route)
            chunk = RouteChunk.new(route: route, entries: entries)
            RenderHelpers.file(route.data_chunk, chunk.to_json,
                               "application/json")
          end
        end

        def chunk_asset_refs
          chunk_files.map do |file|
            SiteBundle::AssetRef.new(
              path: file.path,
              kind: "data",
              media_type: file.media_type,
              checksum: file.checksum,
              size: file.content.bytesize,
            )
          end
        end

        # -- assets ------------------------------------------------------

        def asset_content_files
          @asset_content_files ||= begin
            seen = {}
            files = add_fallback_assets(
              runtime_files + supplied_asset_files,
            ) + profile_asset_files + generated_theme_files +
              generated_engine_files + generated_content_script_files
            files.each_with_object([]) do |file, result|
              next if seen[file.path]

              seen[file.path] = true
              result << file
            end
          end
        end

        # Built site runtime assets. An explicit frontend_dist directory
        # takes precedence; otherwise the checked-in runtime bundle under
        # data/site_runtime is used, falling back to a built frontend
        # directory if one exists locally.
        def runtime_files
          @runtime_files ||= if @frontend_dist.nil?
                               checked_in_runtime_files
                             elsif frontend_dist_missing?
                               []
                             else
                               read_runtime_directory(@frontend_dist)
                             end
        end

        def checked_in_runtime_files
          files = SiteRuntime.files
          return files unless files.empty?

          default = SpaRuntime.default_dist_path
          return [] unless File.directory?(default)

          read_runtime_directory(default)
        end

        def add_fallback_assets(files)
          result = files.dup
          unless result.any? { |file| script_asset?(file) }
            result << RenderHelpers.file(
              APP_SCRIPT_PATH,
              SpaRuntime.script(
                schema_version: SiteBundle::SCHEMA_VERSION,
                contract_version: SiteBundle::CONTRACT_VERSION,
              ),
              "text/javascript",
            )
          end
          unless result.any? { |file| stylesheet_asset?(file) }
            result << RenderHelpers.file(
              APP_STYLESHEET_PATH,
              SpaRuntime.stylesheet,
              "text/css",
            )
          end
          result
        end

        def script_asset?(file)
          file.path.to_s.end_with?(".js", ".mjs")
        end

        def stylesheet_asset?(file)
          file.path.to_s.end_with?(".css")
        end

        def supplied_asset_files
          @supplied_asset_files ||= @asset_files.filter_map do |path, content|
            relative = path.to_s.sub(%r{\A/+}, "")
            next unless FileWriter.safe?(relative)

            RenderHelpers.file(relative, content.to_s)
          end
        end

        def profile_asset_files
          @profile_asset_files ||= (@model.profile_assets || []).map do |asset|
            RenderHelpers.file(asset.path, asset.content, asset.media_type)
          end
        end

        def generated_theme_files
          return [] if theme_stylesheet.nil?

          [RenderHelpers.file(THEME_STYLESHEET_PATH, theme_stylesheet,
                              "text/css")]
        end

        def generated_engine_files
          css = engine_stylesheet
          return [] if css.nil? || css.empty?

          [RenderHelpers.file(ENGINE_STYLESHEET_PATH, css, "text/css")]
        end

        def engine_stylesheet
          @engine_stylesheet ||= Metanorma::Html::AssetPipeline.new
            .compile_css(components_only: true)
        rescue LoadError, StandardError
          nil
        end

        def generated_content_script_files
          script = ContentEnhancements.script
          return [] if script.empty?

          [RenderHelpers.file(CONTENT_SCRIPT_PATH, script, "text/javascript")]
        end

        def theme_stylesheet
          @theme_stylesheet ||= begin
            parts = [
              RenderHelpers.theme_stylesheet(
                @model.theme_tokens,
                accessibility: @model.site_profile&.accessibility,
              ),
              RenderHelpers.profile_stylesheet(@model.site_profile,
                                               @model.theme_tokens),
            ].compact.map(&:strip).reject(&:empty?)
            parts.empty? ? nil : parts.join("\n")
          end
        end

        def profile_style_block
          css = RenderHelpers.profile_stylesheet(@model.site_profile,
                                                 @model.theme_tokens)
          css.strip.empty? ? "" : "<style data-metanorma-profile=\"site-profile\">\n#{css}\n</style>"
        end

        def theme_link_lines(meta)
          tokens = @model.theme_tokens
          profile = @model.site_profile
          font_url = tokens&.font_url.to_s.strip
          if font_url.empty?
            font_url = profile&.typography&.font_url.to_s.strip
          end
          lines = []
          if font_url.match?(%r{\Ahttps?://}i)
            lines << "  <link rel=\"stylesheet\" " \
                     "href=\"#{esc(font_url)}\">"
          end
          unless theme_stylesheet.nil?
            lines << "  <link rel=\"stylesheet\" " \
                     "href=\"#{esc(meta.href_for(THEME_STYLESHEET_PATH))}\">"
          end
          unless engine_stylesheet.nil? || engine_stylesheet.empty?
            lines << "  <link rel=\"stylesheet\" " \
                     "href=\"#{esc(meta.href_for(ENGINE_STYLESHEET_PATH))}\">"
          end
          if tokens && !tokens.stylesheet.to_s.empty?
            href = meta.href_for(tokens.stylesheet)
            lines << "  <link rel=\"stylesheet\" href=\"#{esc(href)}\">"
          end
          lines
        end

        def frontend_dist_files
          @frontend_dist_files ||= if frontend_dist_missing?
                                     []
                                   else
                                     read_frontend_dist_files
                                   end
        end

        def frontend_dist_directory
          return @frontend_dist.to_s unless @frontend_dist.nil?

          default = SpaRuntime.default_dist_path
          File.directory?(default) ? default : ""
        end

        def frontend_dist_missing?
          return false if @frontend_dist.nil?

          path = @frontend_dist.to_s
          path.empty? || !File.directory?(path)
        end

        def read_runtime_directory(root)
          base = Pathname.new(root)
          Dir.glob(File.join(root.to_s, "**", "*")).filter_map do |path|
            next unless File.file?(path)

            emitted = runtime_emitted_path(path, base)
            next if emitted.nil?

            RenderHelpers.file(emitted, File.binread(path))
          end
        end

        def runtime_emitted_path(path, base)
          relative = Pathname.new(path).relative_path_from(base).to_s
          return nil if relative == "index.html"

          emitted = "assets/#{relative}"
          FileWriter.safe?(emitted) ? emitted : nil
        end

        def app_script_path
          @app_script_path ||= begin
            files = asset_content_files
            found = files.find { |file| file.path.end_with?("app.iife.js") } ||
              files.find { |file| file.path.end_with?(".js") }
            found&.path || APP_SCRIPT_PATH
          end
        end

        def app_stylesheet_path
          @app_stylesheet_path ||= begin
            files = asset_content_files
            found = files.find { |file| file.path.end_with?("app.css") } ||
              files.find { |file| file.path.end_with?(".css") }
            found&.path || APP_STYLESHEET_PATH
          end
        end

        def shell_asset_refs
          [
            shell_asset_ref(app_script_path, "script", "text/javascript", true),
            shell_asset_ref(app_stylesheet_path, "stylesheet", "text/css",
                            false),
          ]
        end

        def shell_asset_ref(path, kind, media_type, preload)
          file = asset_content_files.find { |item| item.path == path }
          SiteBundle::AssetRef.new(
            path: path,
            kind: kind,
            media_type: media_type,
            checksum: file&.checksum,
            size: file&.content&.bytesize,
            preload: preload,
          )
        end
      end
    end
  end
end
