# frozen_string_literal: true

require "cgi"
require "digest"
require "json"

module Metanorma
  module Document
    class SiteModel
      # Shared deterministic rendering helpers for the site serializers.
      module RenderHelpers
        MEDIA_TYPES = {
          ".html" => "text/html",
          ".htm" => "text/html",
          ".js" => "text/javascript",
          ".mjs" => "text/javascript",
          ".css" => "text/css",
          ".json" => "application/json",
          ".svg" => "image/svg+xml",
          ".png" => "image/png",
          ".jpg" => "image/jpeg",
          ".jpeg" => "image/jpeg",
          ".gif" => "image/gif",
          ".webp" => "image/webp",
          ".woff2" => "font/woff2",
          ".woff" => "font/woff",
          ".ttf" => "font/ttf",
          ".xml" => "application/xml",
          ".txt" => "text/plain",
        }.freeze

        module_function

        def escape(text)
          CGI.escapeHTML(text.to_s)
        end

        def checksum(content)
          Digest::SHA256.hexdigest(content.to_s)
        end

        DEFAULT_THEME_MODES = %w[light dark system].freeze

        def theme_profile_name(model)
          tokens = model.theme_tokens
          name = tokens&.profile_name.to_s
          name = tokens&.theme_name.to_s if name.empty?
          name = model.theme&.name.to_s if name.empty?
          name
        end

        # Inline bootstrap that sets the initial theme mode/profile before
        # first paint, honouring a stored preference and the profile's
        # declared modes. Returns a script body without <script> tags.
        def theme_bootstrap(model)
          tokens = model.theme_tokens
          profile = model.site_profile
          modes = Array(tokens&.modes)
          modes = Array(profile&.theme&.modes) if modes.empty?
          modes = modes.map { |mode| mode.to_s.strip }.reject(&:empty?).uniq
          modes = DEFAULT_THEME_MODES.dup if modes.empty?
          modes << "system" unless modes.include?("system")
          default_mode = tokens&.default_mode.to_s
          default_mode = profile&.theme&.default_mode.to_s if default_mode.empty?
          default_mode = "system" unless modes.include?(default_mode)
          profile_name = tokens&.profile_name.to_s
          profile_name = tokens&.theme_name.to_s if profile_name.empty?
          profile_name = model.theme&.name.to_s if profile_name.empty?
          profile_line = if profile_name.empty?
                           ""
                         else
                           "root.setAttribute('data-theme-profile'," \
                             "#{JSON.generate(profile_name)});"
                         end
          <<~JS.strip
            (function(){try{
            var modes=#{JSON.generate(modes)};
            var mode=localStorage.getItem('metanorma-site-theme');
            if(!mode||modes.indexOf(mode)<0){mode=#{JSON.generate(default_mode)};}
            var resolved=mode;
            if(mode==='system'){resolved=(window.matchMedia&&window.matchMedia('(prefers-color-scheme: dark)').matches)?'dark':'light';}
            var root=document.documentElement;
            root.setAttribute('data-theme',resolved);
            root.setAttribute('data-theme-mode',mode);
            root.setAttribute('data-theme-modes',modes.join(','));
            #{profile_line}
            root.style.colorScheme=(resolved==='dark'||resolved==='oled'||resolved==='night')?'dark':'light';
            }catch(e){}})();
          JS
        end

        def media_type_for(path)
          extension = File.extname(path.to_s).downcase
          MEDIA_TYPES.fetch(extension, "application/octet-stream")
        end

        def asset_kind(path, media_type)
          case media_type
          when "text/javascript" then "script"
          when "text/css" then "stylesheet"
          when "application/json" then "data"
          when /^image\// then "image"
          when /^font\// then "font"
          else
            extension = File.extname(path.to_s).downcase
            extension.empty? ? "file" : extension.delete_prefix(".")
          end
        end

        def absolute_url(base_url, path, base_path: nil)
          base = base_url.to_s
          value = path.to_s
          return value if base.empty?

          value = strip_base_path(value, base, base_path) unless base_path.to_s.empty?
          base = base.sub(%r{/+\z}, "")
          return base if value.empty?
          return "#{base}#{value}" if value.start_with?("/")

          "#{base}/#{value}"
        end

        def strip_base_path(value, base, base_path)
          base_uri_path = base.sub(%r{\A[a-z][a-z0-9+.-]*://[^/]*}i, "")
          return value unless base_uri_path == base_path ||
            base_uri_path.end_with?(base_path)
          return value unless value == base_path ||
            value.start_with?("#{base_path}/")

          stripped = value.delete_prefix(base_path)
          stripped.empty? ? "/" : stripped
        end

        def sitemap_xml(model)
          entries = model.sitemap&.entries || []
          lines = [
            '<?xml version="1.0" encoding="UTF-8"?>',
            '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" ' \
            'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
          ]
          entries.each do |entry|
            lines << "  <url>"
            lines << "    <loc>#{escape(entry.url || entry.path)}</loc>"
            Array(entry.alternates).each do |alternate|
              href = alternate.href || alternate.path
              lines << "    <xhtml:link rel=\"alternate\" " \
                       "hreflang=\"#{escape(alternate.hreflang)}\" " \
                       "href=\"#{escape(href)}\"/>"
            end
            lines << "  </url>"
          end
          lines << "</urlset>"
          "#{lines.join("\n")}\n"
        end

        def robots_txt(model)
          robots = model.robots
          return "User-agent: *\nAllow: /\n" if robots.nil?

          lines = ["User-agent: #{robots.user_agent || '*'}", ""]
          Array(robots.allow).each { |path| lines << "Allow: #{path}" }
          Array(robots.disallow).each { |path| lines << "Disallow: #{path}" }
          if robots.sitemap_url.to_s != ""
            lines << "Sitemap: #{robots.sitemap_url}"
          end
          "#{lines.join("\n")}\n"
        end

        def file(path, content, media_type = nil)
          EmittedFile.new(
            path: path,
            media_type: media_type || media_type_for(path),
            content: content.to_s,
            checksum: checksum(content),
          )
        end

        CSS_VARIABLE = /\A--[a-z0-9-]+\z/

        # CSS custom properties and generic rules derived from site/theme
        # profile tokens. No palette or font values live in the engine; the
        # rules reference the profile-declared variables.
        def theme_stylesheet(tokens, accessibility: nil)
          return nil if tokens.nil?

          lines = theme_variable_block(tokens.css_variables)
          lines.concat(theme_rules(tokens, accessibility))
          lines.empty? ? nil : lines.join("\n")
        end

        def theme_variable_block(variables)
          return [] unless variables.is_a?(Hash)

          entries = variables.filter_map do |name, value|
            key = name.to_s
            next unless key.match?(CSS_VARIABLE)

            "  #{key}: #{css_value(value)};"
          end
          return [] if entries.empty?

          [":root {", *entries.sort, "}"]
        end

        def theme_rules(tokens, accessibility)
          rules = []
          mode = tokens.default_mode.to_s
          unless mode.empty?
            scheme = %w[dark oled night].include?(mode) ? "dark" : "light"
            rules << "html { color-scheme: #{scheme}; }"
          end
          variables = tokens.css_variables.is_a?(Hash) ? tokens.css_variables : {}
          if variables["--site-font-body"]
            rules << "body { font-family: var(--site-font-body, " \
                     "system-ui, sans-serif); }"
          end
          if variables["--site-color-primary"]
            rules << "a { color: var(--site-color-primary, currentColor); }"
          end
          rules.concat(runtime_variable_rules(variables))
          rules.concat(focus_rules(variables, accessibility))
          rules.concat(motion_rules(accessibility))
          rules
        end

        # Map the profile palette tokens onto the runtime site variables
        # used by the SPA shell and static stylesheet.
        def runtime_variable_rules(variables)
          primary = css_value(variables["--site-color-primary"]).strip
          return [] if primary.empty?

          primary_light = css_value(variables["--site-color-primary-light"]).strip
          soft = if primary_light.empty?
                   "color-mix(in srgb, #{primary} 12%, transparent)"
                 else
                   primary_light
                 end
          [":root {",
           "  --site-accent: #{primary};",
           "  --site-accent-soft: #{soft};",
           "  --site-on-accent: #ffffff;",
           "}"]
        end

        def focus_rules(variables, accessibility)
          return [] unless accessibility.nil? || accessibility.focus_visible
          return [] unless variables["--site-color-accent"]

          [":focus-visible { outline: 2px solid " \
           "var(--site-color-accent, currentColor); outline-offset: 2px; }"]
        end

        def motion_rules(accessibility)
          return [] unless accessibility.nil? || accessibility.reduced_motion

          [
            "@media (prefers-reduced-motion: reduce) {",
            "  *, *::before, *::after { animation-duration: 0.01ms " \
            "!important; animation-iteration-count: 1 !important; " \
            "transition-duration: 0.01ms !important; scroll-behavior: auto " \
            "!important; }",
            "}",
          ]
        end

        def css_value(value)
          value.to_s.gsub(/[\r\n;{}<>]/, "")
        end
      end
    end
  end
end
