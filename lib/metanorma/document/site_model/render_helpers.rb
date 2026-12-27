# frozen_string_literal: true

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
          Metanorma::Utils.escape_html(text)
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

        # -- site profile branding ---------------------------------------
        #
        # The profile palette/typography are published to the runtime as CSS
        # custom properties. The SPA runtime applies the same values inline
        # from site-bundle.json, so a profile brands the site even when the
        # generated theme.css is not loaded.

        DARK_MODES = %w[dark oled night].freeze
        SYSTEM_MODE = "system"

        PALETTE_FALLBACK_VARIABLES = {
          primary: "--site-color-primary",
          accent: "--site-color-accent",
          accent_deep: "--site-color-accent-deep",
          primary_light: "--site-color-primary-light",
          accent_light: "--site-color-accent-light",
          warm: "--site-color-warm",
          warm_light: "--site-color-warm-light",
          gradient: "--site-color-gradient",
        }.freeze

        def profile_palette(profile, tokens)
          values = {}
          Collection::SiteProfile::Palette::NAMES.each do |name|
            raw = palette_field(profile&.palette, name)
            raw = palette_field(tokens&.palette, name) if raw.empty?
            if raw.empty?
              variable = PALETTE_FALLBACK_VARIABLES[name]
              raw = css_value(tokens&.css_variables&.fetch(variable, "")).strip
            end
            values[name] = raw unless raw.empty?
          end
          values
        end

        def palette_field(palette, name)
          return "" if palette.nil?

          palette.public_send(name).to_s.strip
        end

        def profile_typography(profile, tokens)
          source = profile&.typography
          tokens_source = tokens&.typography
          variables = tokens&.css_variables || {}
          {
            font_body: typography_field(source, tokens_source, :font_body,
                                        "--site-font-body", variables),
            font_sans: typography_field(source, tokens_source, :font_sans,
                                        "--site-font-sans", variables),
            font_mono: typography_field(source, tokens_source, :font_mono,
                                        "--site-font-mono", variables),
            font_url: typography_field(source, tokens_source, :font_url, nil, {}),
          }
        end

        def typography_field(source, tokens_source, name, variable, variables)
          value = source&.public_send(name).to_s.strip
          value = tokens_source&.public_send(name).to_s.strip if value.empty?
          if value.empty? && variable
            value = css_value(variables.fetch(variable, "")).strip
          end
          value
        end

        def profile_mode_list(profile, tokens)
          modes = Array(tokens&.modes).map { |mode| mode.to_s.strip }
          if modes.reject(&:empty?).empty?
            modes = Array(profile&.theme&.modes).map { |mode| mode.to_s.strip }
          end
          modes = modes.reject(&:empty?).uniq
          modes = DEFAULT_THEME_MODES.dup if modes.empty?
          modes << SYSTEM_MODE unless modes.include?(SYSTEM_MODE)
          modes
        end

        def profile_font_family(family)
          clean = family.to_s.gsub(/["\\]/, "").strip
          clean.empty? ? "" : "\"#{clean}\", system-ui, sans-serif"
        end

        def css_block(selector, variables)
          entries = variables.filter_map do |name, value|
            next if value.to_s.strip.empty?

            "  #{name}: #{value};"
          end
          return "" if entries.empty?

          "#{selector} {\n#{entries.join("\n")}\n}"
        end

        def brand_variable_block(palette, typography)
          block = {}
          primary = palette[:primary].to_s
          accent = palette[:accent].to_s
          accent_deep = palette[:accent_deep].to_s
          accent_deep = accent if accent_deep.empty?
          block["--site-brand-primary"] = primary unless primary.empty?
          block["--site-brand-accent"] = accent unless accent.empty?
          block["--site-brand-accent-deep"] = accent_deep unless accent_deep.empty?
          unless palette[:primary_light].to_s.empty?
            block["--site-brand-primary-light"] = palette[:primary_light]
          end
          unless palette[:accent_light].to_s.empty?
            block["--site-brand-accent-light"] = palette[:accent_light]
          end
          block["--site-warm"] = palette[:warm] unless palette[:warm].to_s.empty?
          unless palette[:warm_light].to_s.empty?
            block["--site-warm-light"] = palette[:warm_light]
          end
          gradient = palette[:gradient].to_s
          if gradient.empty? && !primary.empty? && !accent.empty?
            gradient = "linear-gradient(135deg, #{primary} 0%, #{accent} 100%)"
          end
          block["--site-brand-gradient"] = gradient unless gradient.empty?
          body = profile_font_family(typography[:font_body])
          sans = profile_font_family(typography[:font_sans])
          mono = typography[:font_mono].to_s.gsub(/["\\]/, "").strip
          block["--site-font-body"] = body unless body.empty?
          block["--site-font-sans"] = sans unless sans.empty?
          block["--site-font-mono"] = "\"#{mono}\", ui-monospace, monospace" unless mono.empty?
          block.compact
        end

        # Mode variables derived from the palette. Mirrors frontend/src/site/
        # utils/profile.ts modeVariables() so SPA and static pages agree.
        def profile_mode_block(palette, mode)
          block = {}
          primary = palette[:primary].to_s
          accent = palette[:accent].to_s
          accent_deep = palette[:accent_deep].to_s
          accent_deep = accent if accent_deep.empty?
          primary_light = palette[:primary_light].to_s
          accent_light = palette[:accent_light].to_s
          warm = palette[:warm].to_s
          warm_light = palette[:warm_light].to_s
          if DARK_MODES.include?(mode)
            block["--site-accent"] = "color-mix(in oklab, #{accent_deep} 72%, white)" unless accent_deep.empty?
            block["--site-accent-soft"] = "color-mix(in srgb, #{accent} 22%, transparent)" unless accent.empty?
            unless primary.empty?
              block["--site-topbar-bg"] = mode == "oled" ? "color-mix(in srgb, #000000 88%, transparent)" : "color-mix(in srgb, #{primary} 55%, #0a0d12)"
              block["--site-sidebar-bg"] = mode == "oled" ? "#030303" : "color-mix(in srgb, #{primary} 14%, #0b0f14)"
              block["--site-bg"] = mode == "oled" ? "#000000" : "color-mix(in srgb, #{primary} 16%, #0a0d12)"
              block["--site-surface"] = mode == "oled" ? "#060606" : "color-mix(in srgb, #{primary} 22%, #10151b)"
              block["--site-surface-2"] = mode == "oled" ? "#0f0f0f" : "color-mix(in srgb, #{primary} 26%, #171d25)"
              block["--site-border"] = mode == "oled" ? "#1c1c1c" : "color-mix(in srgb, #{primary} 40%, #2a3340)"
            end
            block["--site-mark-bg"] = "color-mix(in srgb, #{warm} 32%, #1a1206)" unless warm.empty?
            block["--site-topbar-text"] = "#ffffff"
            block["--site-topbar-muted"] = "rgba(255, 255, 255, 0.72)"
            block["--site-topbar-border"] = "rgba(255, 255, 255, 0.12)"
            block["--site-topbar-control-bg"] = "rgba(255, 255, 255, 0.1)"
            block["--site-topbar-hover"] = "rgba(255, 255, 255, 0.18)"
          elsif mode == "sepia"
            block["--site-accent"] = "color-mix(in oklab, #{accent_deep} 82%, #10241f)" unless accent_deep.empty?
            block["--site-accent-soft"] = "color-mix(in srgb, #{accent} 16%, transparent)" unless accent.empty?
            block["--site-bg"] = warm_light unless warm_light.empty?
            unless primary.empty?
              block["--site-topbar-bg"] = "color-mix(in srgb, #{primary} 92%, #{warm_light.empty? ? '#fbf6e8' : warm_light})"
              base = primary_light.empty? ? primary : primary_light
              block["--site-sidebar-bg"] = "color-mix(in srgb, #{base} 55%, #{warm_light.empty? ? '#fbf6e8' : warm_light})"
            end
            block["--site-topbar-text"] = "#ffffff"
            block["--site-topbar-muted"] = "rgba(255, 255, 255, 0.78)"
            block["--site-topbar-border"] = "rgba(255, 255, 255, 0.16)"
            block["--site-topbar-control-bg"] = "rgba(255, 255, 255, 0.12)"
            block["--site-topbar-hover"] = "rgba(255, 255, 255, 0.2)"
          else
            block["--site-accent"] = "color-mix(in oklab, #{accent_deep} 86%, #03202a)" unless accent_deep.empty?
            unless accent.empty?
              block["--site-accent-soft"] = accent_light.empty? ? "color-mix(in srgb, #{accent} 12%, transparent)" : accent_light
            end
            block["--site-sidebar-bg"] = primary_light unless primary_light.empty?
            unless primary.empty?
              block["--site-topbar-bg"] = primary
              dark = luminance(primary)
              block["--site-topbar-text"] = dark.nil? || dark < 0.35 ? "#ffffff" : "#0b1220"
              block["--site-topbar-muted"] = dark.nil? || dark < 0.35 ? "rgba(255, 255, 255, 0.74)" : "rgba(11, 18, 32, 0.66)"
              block["--site-topbar-border"] = "rgba(255, 255, 255, 0.14)"
              if dark.nil? || dark < 0.35
                block["--site-topbar-control-bg"] = "rgba(255, 255, 255, 0.1)"
                block["--site-topbar-hover"] = "rgba(255, 255, 255, 0.18)"
              end
            end
            block["--site-mark-bg"] = warm_light.empty? ? warm : warm_light unless warm.empty? && warm_light.empty?
          end
          block
        end

        def luminance(color)
          match = color.to_s.strip.match(/\A#([0-9a-f]{6})\z/i)
          return nil if match.nil?

          hex = match[1]
          channels = [0, 2, 4].map do |offset|
            value = hex[offset, 2].to_i(16) / 255.0
            value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
          end
          0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        end

        # CSS custom-property sheet for a site profile: brand tokens plus a
        # block per declared theme mode. Returns "" when no palette or
        # typography is published.
        def profile_stylesheet(profile, tokens = nil)
          return "" if profile.nil? && tokens.nil?

          palette = profile_palette(profile, tokens)
          typography = profile_typography(profile, tokens)
          blocks = []
          brand = brand_variable_block(palette, typography)
          css = css_block(":root", brand)
          blocks << css unless css.empty?
          return "" if blocks.empty?

          profile_mode_list(profile, tokens).each do |mode|
            next if mode == SYSTEM_MODE

            mode_css = css_block(":root[data-theme=\"#{mode}\"]", profile_mode_block(palette, mode))
            blocks << mode_css unless mode_css.empty?
          end
          blocks.join("\n")
        end

        def profile_label(profile, name, fallback)
          labels = profile&.labels
          value = labels ? labels.public_send(name).to_s : ""
          value.strip.empty? ? fallback : value
        end

        # -- in-document headings ----------------------------------------

        HEADING_TOKEN = /<(\/?)(div|h[1-4])\b([^>]*)>/i
        ID_ATTRIBUTE = /\bid\s*=\s*(["'])(.*?)\1/i
        CLASS_ATTRIBUTE = /\bclass\s*=\s*(["'])(.*?)\1/i
        HEADING_SKIP_CLASSES = %w[
          title-section doc-title document-boilerplate boilerplate toc
          contents footnotes-section
        ].freeze
        CONTENTS_TITLE = /\A(?:contents|table of contents|sommaire)\z/i

        # Extracts in-document headings from rendered content HTML when the
        # serializer did not record `content.headings`. Understands
        # Metanorma clause markup where the anchor lives on the wrapper
        # (`<div id="A-101"><h2>…`). Mirrors frontend utils/headings.ts.
        def headings_from_html(html)
          source = html.to_s
          return [] if source.empty?

          has_main = source.match?(/<[^>]*class\s*=\s*(["'])[^"']*\bmain-section\b/i)
          frames = []
          headings = []
          seen = {}
          position = 0
          while (match = source.match(HEADING_TOKEN, position))
            closing = match[1] == "/"
            name = match[2].downcase
            attrs = match[3].to_s
            token_end = match.end(0)
            if name == "div"
              if closing
                frames.pop
              else
                klass = attrs.match(CLASS_ATTRIBUTE)
                classes = klass ? klass[2].split : []
                frames.push(
                  id: attrs.match(ID_ATTRIBUTE)&.[](2),
                  skip: !(classes & HEADING_SKIP_CLASSES).empty?,
                )
              end
              position = token_end
              next
            end
            if closing
              position = token_end
              next
            end
            level = name[1].to_i
            close = source.index(%r{</#{name}\s*>}i, token_end)
            if close.nil?
              position = token_end
              next
            end
            inner = source[token_end...close]
            position = close + name.length + 3
            next if frames.any? { |frame| frame[:skip] }

            text = heading_inner_text(inner)
            next if text.empty? || text.match?(CONTENTS_TITLE)

            own_id = attrs.match(ID_ATTRIBUTE)&.[](2).to_s
            enclosed = frames.reverse.find do |frame|
              !frame[:id].to_s.empty?
            end
            anchor = own_id.empty? ? enclosed&.fetch(:id).to_s : own_id
            next if level == 1 && !(has_main && !anchor.empty?)
            next if anchor.empty? || seen[anchor]

            seen[anchor] = true
            headings << Heading.new(id: anchor, text: text, level: level)
          end
          normalize_heading_levels(headings)
        end

        def heading_inner_text(inner)
          text = inner.to_s.gsub(/<[^>]*>/, "")
          text = text.gsub(/&nbsp;/i, " ")
          text = Metanorma::Utils.unescape_html(text)
          text.gsub(/[\s\u00a0]+/, " ").strip
        end

        def normalize_heading_levels(headings)
          return headings if headings.empty?

          min = headings.map(&:level).min
          headings.map do |heading|
            Heading.new(
              id: heading.id,
              text: heading.text,
              level: [4, heading.level.to_i - min + 2].min,
            )
          end
        end
      end
    end
  end
end
