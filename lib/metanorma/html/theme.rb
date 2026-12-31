# frozen_string_literal: true

require "yaml"

module Metanorma
  module Html
    class Theme < Lutaml::Model::Serializable
      THEMES_DIR = File.join(File.dirname(__FILE__), "..", "..", "..", "data",
                             "themes").freeze
      TEMPLATES_ROOT = File.join(File.dirname(__FILE__), "templates").freeze
      LOGO_DIR = File.expand_path("../../../data/logos", __dir__).freeze
      BOOLEAN_VALUES = [true, false].freeze

      # Explicit composition: defaults belong to the selected parent, never to
      # an unregistered flavor fallback. Child logo collections replace the parent's.
      attribute :extends, :string

      # --- Primary palette ---
      attribute :primary, :string, default: -> { "#28388A" }
      attribute :accent, :string, default: -> { "#9C60C1" }
      attribute :gradient, :string, default: -> {
        "linear-gradient(135deg, #28388A 0%, #3a4ba0 50%, #9C60C1 100%)"
      }
      attribute :primary_light, :string, default: -> { "#eef0f8" }
      attribute :accent_light, :string, default: -> { "#f5eef9" }
      attribute :primary_dark, :string, default: -> { "#1c2660" }
      attribute :accent_deep, :string
      attribute :warm, :string
      attribute :warm_light, :string

      # --- Text & backgrounds ---
      attribute :text_color, :string, default: -> { "#1a1a2e" }
      attribute :text_light, :string, default: -> { "#4a4a6a" }
      attribute :text_muted, :string, default: -> { "#8888a0" }
      attribute :bg, :string, default: -> { "#fff" }
      attribute :bg_light, :string, default: -> { "#fafbff" }
      attribute :border, :string, default: -> { "#e0e2ee" }
      attribute :sidebar_bg, :string, default: -> { "#f7f7fc" }

      # --- Typography ---
      attribute :font_body, :string, default: -> {
        '"Source Serif 4", "Noto Serif", Georgia, "Times New Roman", serif'
      }
      attribute :font_sans, :string, default: -> {
        '"DM Sans", "Helvetica Neue", Arial, sans-serif'
      }
      attribute :font_mono, :string, default: -> {
        '"JetBrains Mono", "Fira Code", "Courier New", monospace'
      }
      attribute :font_url, :string, default: -> { "https://fonts.googleapis.com/css2?family=DM+Sans:ital,opsz,wght@0,9..40,300..700;1,9..40,300..700&family=Source+Serif+4:ital,opsz,wght@0,8..60,300..700;1,8..60,300..700&family=JetBrains+Mono:wght@400;500&display=swap" }

      # --- Layout constants ---
      attribute :content_max_width, :string, default: -> { "50em" }
      attribute :sidebar_width, :string, default: -> { "260px" }
      attribute :header_height, :string, default: -> { "52px" }
      attribute :radius_sm, :string, default: -> { "4px" }
      attribute :radius_md, :string, default: -> { "8px" }
      attribute :shadow_sm, :string, default: -> {
        "0 1px 3px rgba(40,56,138,0.08)"
      }
      attribute :shadow_md, :string, default: -> {
        "0 4px 12px rgba(40,56,138,0.12)"
      }

      # --- Block element colors ---
      attribute :note_color, :string, default: -> { "var(--mn-accent)" }
      attribute :note_bg, :string, default: -> { "var(--mn-accent-light)" }
      attribute :note_border, :string, default: -> { "var(--mn-accent)" }
      attribute :example_color, :string, default: -> { "#0d9488" }
      attribute :example_bg, :string, default: -> { "rgba(232, 248, 245, 0.6)" }
      attribute :example_border, :string, default: -> { "#0d9488" }
      attribute :admonition_color, :string, default: -> { "#b8860b" }
      attribute :admonition_bg, :string, default: -> {
        "rgba(255, 252, 245, 0.8)"
      }
      attribute :admonition_border, :string, default: -> { "#e8a820" }

      # --- Footer & cover ---
      attribute :footer_border_color, :string
      attribute :cover_separator_color, :string

      # --- Computed CSS (gradients) ---
      attribute :header_background, :string
      attribute :cover_background, :string
      attribute :cover_after_bg, :string
      attribute :cover_before_bg, :string
      attribute :progress_bar_color, :string

      # --- Dark mode overrides ---
      attribute :dark_bg, :string, default: -> { "#0f1118" }
      attribute :dark_bg_light, :string, default: -> { "#1a1d2a" }
      attribute :dark_border, :string, default: -> { "#2e3248" }
      attribute :dark_sidebar, :string, default: -> { "#141620" }
      attribute :dark_text, :string, default: -> { "#e2e6f0" }
      attribute :dark_text_light, :string, default: -> { "#c0c8dc" }
      attribute :dark_text_muted, :string, default: -> { "#96a0b8" }
      attribute :dark_primary_light, :string, default: -> { "#1e2140" }
      attribute :dark_accent_light, :string, default: -> { "#2a2040" }
      attribute :dark_note_bg, :string
      attribute :dark_example_bg, :string
      attribute :dark_admonition_bg, :string
      attribute :dark_code_bg, :string
      attribute :dark_code_border, :string

      # --- Arbitrary per-element CSS overrides ---
      attribute :extra_css, :string

      # --- Publisher site chrome ---
      # The top bar rendered before the document header on standalone
      # document HTML: brand and navigation links (see SiteChrome). The
      # per-document breadcrumb and edition switcher are Generator options.
      attribute :site_chrome, SiteChrome

      # --- Publisher metadata ---
      #
      # Publisher marks are a RECORDS collection (`logos`), one record per
      # file, with the dimensions publisher × use × style × lang as data
      # values (see ThemeLogo). Layout consumption is declared per slot in
      # `logo_slots` (see ThemeLogoSlot): each render slot names the
      # (use × style) combos it draws, with an optional explicitly
      # declared fallback combo. There are no fallbacks and no color or
      # style vocabularies in the mechanism.
      #
      # The logo contract (shared example in
      # spec/support/shared_examples/theme_logo_contract.rb) validates the
      # DECLARED matrix: a non-empty `publishers` list; every record's
      # publisher among the declared names; every declared
      # (publisher × use × style × lang) combination covered exactly
      # once; every referenced file present; every `logo_slots` entry and
      # its fallback resolving to a record; one filename convention
      # across all themes.
      #
      # Filename convention (derived from the installed corpus, where the
      # dominant family is `<org>-logo.svg` — bipm, iec, iho, iso, itu,
      # ogc, iala, pdfa, swf, oiml):
      #
      #   <org>-logo[-<qualifier>...].svg
      #
      # `<org>` is the lowercase publisher slug, the `logo` token is
      # mandatory, and qualifiers are lowercase kebab tokens ordered
      # variant, then style, then language — the language token is LAST
      # (iho's `iho-logo_iho-tile-desc-en.svg`, oiml's
      # `oiml-logo_icon-light.svg`). `-` is the canonical separator; `_`
      # is tolerated inside the qualifier chain as the legacy flavor
      # separator (oiml, iho) and retires on the next asset touch.
      attribute :publishers, :string, collection: true, default: -> { [] }
      attribute :publisher_name, :string
      attribute :logos, ThemeLogo, collection: true, default: -> { [] }
      attribute :logo_slots, ThemeLogoSlot, collection: true,
                                            default: -> { [] }
      attribute :doctype_labels, :hash, default: -> { {} }

      # --- Document identifier formatting ---
      attribute :doc_id_strip_prefix, :string

      # --- Section ordering ---
      # Template paths resolve through the flavor theme directory first.
      attribute :cover_template, :string
      attribute :titlepage_template, :string
      attribute :intro_template, :string
      attribute :boilerplate_placement, :string, default: -> { "after_cover" }
      attribute :cover_notes_slot, :string, default: -> { "cover" }

      attribute :preface_order, :string, collection: true, default: -> {
        %w[foreword introduction abstract clause acknowledgements executivesummary]
      }
      attribute :clause_order, :string, collection: true, default: -> {
        %w[sections annex bibliography indexsect]
      }
      attribute :preface_wrap, :boolean, default: -> { false }
      attribute :toc_filter_types, :string, collection: true, default: -> { [] }
      attribute :collapsible_examples, :boolean, default: -> { false }

      # --- Non-YAML state (set programmatically) ---
      attr_accessor :theme_dir, :inherited_theme_dirs

      # Additional theme directories registered by flavor gems (e.g.
      # metanorma-oiml). Searched before the built-in THEMES_DIR so a
      # flavor can ship its own `themes/<flavor>/theme.yaml` (directory
      # form, with assets/templates/custom.css alongside) outside this gem.
      @extra_themes_dirs = []

      # Single-theme directories registered by homes whose registered
      # directory IS the theme directory (a taste's data/<taste>/ carrying
      # theme.yaml directly), rather than a parent of <name>/theme.yaml
      # children. The directory's basename is the theme name. Searched
      # before the extra themes dirs: a homed theme outranks every
      # engine-hosted copy, which lets the asset-free-engine migration
      # (metanorma-document#219) move one home at a time.
      @single_theme_dirs = []
      @ractor_extra_themes_dirs = [].freeze
      @ractor_single_theme_dirs = [].freeze

      class << self
        def extra_themes_dirs
          Ractor.current == Ractor.main ? @extra_themes_dirs : @ractor_extra_themes_dirs
        end

        def single_theme_dirs
          Ractor.current == Ractor.main ? @single_theme_dirs : @ractor_single_theme_dirs
        end

        def register_themes_dir(dir)
          @extra_themes_dirs.unshift(File.expand_path(dir))
          publish_ractor_state!
        end

        def register_theme_dir(dir)
          @single_theme_dirs.unshift(File.expand_path(dir))
          publish_ractor_state!
        end

        def publish_ractor_state!
          return unless Ractor.current == Ractor.main

          @ractor_extra_themes_dirs =
            Ractor.make_shareable(@extra_themes_dirs.dup.freeze)
          @ractor_single_theme_dirs =
            Ractor.make_shareable(@single_theme_dirs.dup.freeze)
        rescue Ractor::Error
          nil
        end

        def themes_dirs
          extra_themes_dirs + [THEMES_DIR]
        end
      end

      # A theme loaded from the theme registries is shared by every render
      # of the Context: parsing the YAML and its parent theme is the same
      # answer for every page. The cached prototype is never handed out —
      # each caller gets its own dup, because rendering applies document
      # fonts to the theme it renders with.
      def self.load(flavor, chain: [])
        name = flavor.to_s
        validate_theme_name!(name, chain)
        return load_uncached(name, chain) unless chain.empty?

        cached_theme(name)
      end

      def self.validate_theme_name!(name, chain)
        unless /\A[a-z0-9][a-z0-9_-]*\z/.match?(name)
          raise ArgumentError, "Invalid theme name: #{name.inspect}"
        end
        return unless chain.include?(name)

        raise ArgumentError,
              "Theme inheritance cycle: #{(chain + [name]).join(' -> ')}"
      end

      def self.cached_theme(name)
        context = Metanorma::Context.current
        cache = context.fetch(:metanorma_html_theme_cache) { {} }
        key = [name, extra_themes_dirs.dup, single_theme_dirs.dup]
        prototype = cache[key] ||
          context.synchronize(:metanorma_html_theme_cache) do
            cache[key] ||= load_uncached(name, [])
          end
        prototype.dup
      end

      def self.load_uncached(name, chain)
        single_theme_dirs.each do |dir|
          next unless File.basename(dir) == name

          path = File.join(dir, "theme.yaml")
          next unless File.file?(path)

          return from_config(path, dir, chain + [name])
        end
        themes_dirs.each do |root|
          directory = File.join(root, name, "theme.yaml")
          flat = File.join(root, "#{name}.yaml")
          path = [directory, flat].find { |candidate| File.file?(candidate) }
          next unless path

          dir = path == directory ? File.dirname(path) : nil
          return from_config(path, dir, chain + [name])
        end
        raise ArgumentError,
              "Unknown HTML theme: #{name} (available themes: " \
              "#{available_theme_names.join(', ')})"
      end

      # Every theme name load can resolve, across all registered theme
      # directories: single-theme homes (registered <dir>/theme.yaml
      # where the dir basename is the name), directory themes
      # (name/theme.yaml) and flat themes (name.yaml). Diagnostic
      # companion to the unknown-theme error.
      def self.available_theme_names
        singles = single_theme_dirs
          .select { |dir| File.file?(File.join(dir, "theme.yaml")) }
          .map { |dir| File.basename(dir) }
        (singles + themes_dirs.flat_map do |root|
          entries = Dir.children(root)
          directory = entries.select do |entry|
            File.file?(File.join(root, entry, "theme.yaml"))
          end
          flat = entries.select do |entry|
            entry.end_with?(".yaml") && File.file?(File.join(root, entry))
          end.map { |entry| entry.delete_suffix(".yaml") }
          directory + flat
        end).sort.uniq
      end

      def self.from_file(path)
        from_config(path, nil, [])
      end

      def self.from_directory(path, flavor, themes_dir = THEMES_DIR)
        from_config(path, File.join(themes_dir, flavor.to_s), [flavor.to_s])
      end

      def self.from_theme_dir(dir)
        from_config(File.join(dir, "theme.yaml"), dir, [])
      end

      def self.from_config(path, dir, chain)
        config = YAML.safe_load_file(path, aliases: false)
        config = map_legacy_logos_light(config, path)
        validate_config!(config, path)
        parent = load(config["extends"], chain: chain) if config["extends"]
        # Only explicit child keys replace parent values, including empty maps
        # and arrays. Deserializing the child first would inject its defaults.
        inherited = parent ? YAML.safe_load(parent.to_yaml, aliases: false) : {}
        theme = from_yaml(inherited.merge(config).to_yaml)
        theme.theme_dir = dir
        theme.inherited_theme_dirs = parent ? parent.resource_dirs : []
        theme
      end

      # Flavor gems published before the logo records schema still carry
      # `logos_light: {publisher: file}`. That hash always meant the cover
      # mark in the light style, so it maps to one such record per
      # publisher plus a cover slot, exactly what the engine themes
      # declare. The other retired hashes have no such single meaning and
      # stay rejected by validate_config!.
      def self.map_legacy_logos_light(config, path)
        return config unless config.is_a?(Hash) && config.key?("logos_light")

        if config.key?("logos") || config.key?("logo_slots")
          raise ArgumentError,
                "Theme sets logos_light together with logos or logo_slots: #{path}"
        end
        legacy = config["logos_light"] || {}
        unless legacy.is_a?(Hash) && legacy.all? { |k, v| k.is_a?(String) && v.is_a?(String) }
          raise ArgumentError, "Invalid theme value for logos_light: #{path}"
        end

        warn "metanorma-document: theme #{path} uses the retired logos_light " \
             "key; read as cover/color-light logos records"
        mapped = config.except("logos_light")
        return mapped if legacy.empty?

        mapped.merge(
          "logos" => legacy.map do |publisher, file|
            { "publisher" => publisher, "use" => "cover",
              "style" => "color-light", "file" => file }
          end,
          "logo_slots" => [{ "slot" => "cover", "use" => "cover",
                             "style" => "color-light" }],
        )
      end

      LOGO_RECORD_KEYS = %w[publisher use style file].freeze
      LOGO_SLOT_KEYS = %w[slot use style].freeze

      def self.validate_config!(config, path)
        raise ArgumentError, "Theme must be a mapping: #{path}" unless config.is_a?(Hash)

        config.each do |key, value|
          definition = attributes[key.to_sym] if key.is_a?(String)
          raise ArgumentError, "Unknown theme key #{key.inspect}: #{path}" unless definition
          next if value.nil?

          unless valid_theme_value?(definition, value)
            raise ArgumentError, "Invalid theme value for #{key}: #{path}"
          end
        end
        validate_logo_records!(config, path)
      end

      # A theme value must match its attribute's declaration: a record (or a
      # collection of records) carries the record class's own attributes,
      # recursively; collections of scalars, hashes and booleans keep their
      # declared types.
      def self.valid_theme_value?(definition, value)
        type = definition.type
        if record_type?(type)
          if definition.collection?
            value.is_a?(Array) && value.all? { |item| valid_record_value?(type, item) }
          else
            valid_record_value?(type, value)
          end
        elsif definition.collection?
          value.is_a?(Array) && value.all?(String)
        elsif type == Lutaml::Model::Type::Hash
          value.is_a?(Hash) && value.all? { |k, v| k.is_a?(String) && v.is_a?(String) }
        elsif type == Lutaml::Model::Type::Boolean
          BOOLEAN_VALUES.include?(value)
        else
          value.is_a?(String)
        end
      end

      def self.record_type?(type)
        type.is_a?(Class) && type < Lutaml::Model::Serializable
      end

      def self.valid_record_value?(klass, value)
        return false unless value.is_a?(Hash) && value.keys.all?(String)

        value.all? do |key, item|
          definition = klass.attributes[key.to_sym]
          next false unless definition
          next true if item.nil?

          valid_theme_value?(definition, item)
        end
      end

      # Record entries are string-keyed string-valued mappings carrying
      # their required dimensions explicitly — nothing implicit.
      def self.validate_logo_records!(config, path)
        record_keys = LOGO_RECORD_KEYS
        Array(config["logos"]).each do |entry|
          missing = record_keys.select do |key|
            entry[key].nil? || entry[key].empty?
          end
          next if missing.empty?

          raise ArgumentError,
                "logo record missing #{missing.join(', ')}: #{path}"
        end
        slot_keys = LOGO_SLOT_KEYS
        Array(config["logo_slots"]).each do |entry|
          missing = slot_keys.select do |key|
            entry[key].nil? || entry[key].empty?
          end
          next if missing.empty?

          raise ArgumentError,
                "logo slot record missing #{missing.join(', ')}: #{path}"
        end
      end

      # Theme resource APIs search the same composition chain as the data.
      def resource_dirs
        [theme_dir, *inherited_theme_dirs].compact.uniq
      end

      # The (use × style) combos a render slot draws, in declared order.
      def logo_slots_for(slot)
        logo_slots.select { |entry| entry.slot == slot }
      end

      # Exact-match resolution of one mark file against the records:
      # publisher, use and style must match, and the language dimension
      # must match — a record without lang covers every document language,
      # a record with lang matches that language only. A miss returns nil:
      # the caller skips the slot and raises a typed diagnostic. There are
      # no fallbacks in the mechanism.
      def logo_file(publisher:, use:, style:, lang: nil)
        logos.find do |record|
          record.publisher == publisher && record.use == use &&
            record.style == style && (record.lang.nil? || record.lang == lang)
        end&.file
      end

      # Logo assets resolve through the theme's asset directory, then the
      # engine's shared logos directory (flat themes carry no theme_dir).
      def resolve_logo_asset(filename)
        resolve_asset(filename) || File.join(LOGO_DIR, filename)
      end

      def theme_templates_dir
        theme_template_directories.first
      end

      # The renderer asks for the template directories on every
      # render_liquid to key its resolver; the filesystem answer is
      # fixed for the theme instance (resource_dirs reads immutable
      # configuration), so it is probed once.
      def theme_template_directories
        @theme_template_directories ||= resource_dirs.map { |dir| File.join(dir, "templates") }
          .select { |dir| File.directory?(dir) }
      end

      def theme_assets_dir
        @theme_assets_dir ||= resource_dirs.map { |dir| File.join(dir, "assets") }
          .find { |dir| File.directory?(dir) }
      end

      def theme_css_path
        resource_path("custom.css")
      end

      def resolve_template(template_name)
        resource_path("templates", template_name) ||
          File.join(TEMPLATES_ROOT, template_name)
      end

      def resolve_asset(filename)
        resource_path("assets", filename)
      end

      def resource_path(*parts)
        resource_dirs.each do |dir|
          root = File.expand_path(dir)
          path = File.expand_path(File.join(root, *parts))
          unless path.start_with?("#{root}/")
            raise ArgumentError, "Theme resource escapes its directory: #{parts.join('/')}"
          end
          return path if File.file?(path)
        end
        nil
      end

      def to_css_root
        root = <<~CSS
          :root {
            --mn-primary: #{primary};
            --mn-accent: #{accent};
            --mn-gradient: #{gradient};
            --mn-primary-light: #{primary_light};
            --mn-accent-light: #{accent_light};
            --mn-primary-dark: #{primary_dark};
            --color-text: #{text_color};
            --color-text-light: #{text_light};
            --color-text-muted: #{text_muted};
            --color-bg: #{bg};
            --color-bg-light: #{bg_light};
            --color-border: #{border};
            --color-sidebar-bg: #{sidebar_bg};
            --font-body: #{font_body};
            --font-sans: #{font_sans};
            --font-mono: #{font_mono};
            --content-max-width: #{content_max_width};
            --sidebar-width: #{sidebar_width};
            --header-height: #{header_height};
            --radius-sm: #{radius_sm};
            --radius-md: #{radius_md};
            --shadow-sm: #{shadow_sm};
            --shadow-md: #{shadow_md};
            --note-bg: #{note_bg};
            --note-border: #{note_border};
            --note-color: #{note_color};
            --example-bg: #{example_bg};
            --example-border: #{example_border};
            --example-color: #{example_color};
            --admonition-bg: #{admonition_bg};
            --admonition-border: #{admonition_border};
            --admonition-color: #{admonition_color};
        CSS
        root += "    --mn-accent-deep: #{accent_deep};\n" if accent_deep
        root += "    --mn-warm: #{warm};\n" if warm
        root += "    --mn-warm-light: #{warm_light};\n" if warm_light
        root += "    --mn-header-bg: #{header_background};\n" if header_background
        root += "    --mn-cover-bg: #{cover_background};\n" if cover_background
        root += "    --mn-progress-color: #{progress_bar_color};\n" if progress_bar_color
        root += "    --mn-footer-border: #{footer_border_color};\n" if footer_border_color
        root += "    --mn-cover-separator: #{cover_separator_color};\n" if cover_separator_color
        root += "  }\n"
        root += generate_dark_mode_block if dark_bg
        root
      end

      def to_css_extras
        css = ""
        css += ".title-section::before { content: \"\"; position: absolute; inset: 0; pointer-events: none; #{cover_before_bg} }\n" if cover_before_bg
        css += ".title-section::after { #{cover_after_bg} }\n" if cover_after_bg
        css += extra_css.to_s if extra_css
        css
      end

      def to_css
        to_css_root + to_css_extras
      end

      private

      def generate_dark_mode_block
        css = ":root[data-theme=\"dark\"] {\n"
        css += "  --color-text: #{dark_text};\n" if dark_text
        css += "  --color-text-light: #{dark_text_light};\n" if dark_text_light
        css += "  --color-text-muted: #{dark_text_muted};\n" if dark_text_muted
        css += "  --color-bg: #{dark_bg};\n" if dark_bg
        css += "  --color-bg-light: #{dark_bg_light};\n" if dark_bg_light
        css += "  --color-border: #{dark_border};\n" if dark_border
        css += "  --color-sidebar-bg: #{dark_sidebar};\n" if dark_sidebar
        css += "  --mn-primary-light: #{dark_primary_light};\n" if dark_primary_light
        css += "  --mn-accent-light: #{dark_accent_light};\n" if dark_accent_light
        css += "  --note-bg: #{dark_note_bg};\n" if dark_note_bg
        css += "  --example-bg: #{dark_example_bg};\n" if dark_example_bg
        css += "  --admonition-bg: #{dark_admonition_bg};\n" if dark_admonition_bg
        css += "}\n"
        css
      end
    end
  end
end
