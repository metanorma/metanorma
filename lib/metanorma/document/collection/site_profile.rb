# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Static, data-only site profile published by a flavor/taste package
      # (for example data/pdfa/site.yaml). Every nested record is a typed
      # lutaml-model so serializers read named fields, never free-form
      # hashes. The profile carries brand, palette, typography, labels,
      # route defaults, metadata/social defaults, search, theme,
      # accessibility and profile/asset references. Navigation and document
      # order are derived from the document model and never declared here.
      class SiteProfile < Lutaml::Model::Serializable
        class Logo < Lutaml::Model::Serializable
          attribute :file, :string
          attribute :alt, :string

          yaml do
            map "file", to: :file
            map "alt", to: :alt
          end

          json do
            map "file", to: :file
            map "alt", to: :alt
          end
        end

        class Brand < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :publisher, :string
          attribute :url, :string
          attribute :home_label, :string
          attribute :logo, Logo

          yaml do
            map "name", to: :name
            map "publisher", to: :publisher
            map "url", to: :url
            map "home_label", to: :home_label
            map "logo", to: :logo
          end

          json do
            map "name", to: :name
            map "publisher", to: :publisher
            map "url", to: :url
            map "home_label", to: :home_label
            map "logo", to: :logo
          end
        end

        class Palette < Lutaml::Model::Serializable
          NAMES = %i[
            primary accent accent_deep primary_light accent_light warm
            warm_light gradient
          ].freeze

          attribute :primary, :string
          attribute :accent, :string
          attribute :accent_deep, :string
          attribute :primary_light, :string
          attribute :accent_light, :string
          attribute :warm, :string
          attribute :warm_light, :string
          attribute :gradient, :string

          yaml do
            map "primary", to: :primary
            map "accent", to: :accent
            map "accent_deep", to: :accent_deep
            map "primary_light", to: :primary_light
            map "accent_light", to: :accent_light
            map "warm", to: :warm
            map "warm_light", to: :warm_light
            map "gradient", to: :gradient
          end

          json do
            map "primary", to: :primary
            map "accent", to: :accent
            map "accent_deep", to: :accent_deep
            map "primary_light", to: :primary_light
            map "accent_light", to: :accent_light
            map "warm", to: :warm
            map "warm_light", to: :warm_light
            map "gradient", to: :gradient
          end
        end

        class Typography < Lutaml::Model::Serializable
          FONT_NAMES = %i[font_body font_sans font_mono].freeze

          attribute :font_body, :string
          attribute :font_sans, :string
          attribute :font_mono, :string
          attribute :font_url, :string

          yaml do
            map "font_body", to: :font_body
            map "font_sans", to: :font_sans
            map "font_mono", to: :font_mono
            map "font_url", to: :font_url
          end

          json do
            map "font_body", to: :font_body
            map "font_sans", to: :font_sans
            map "font_mono", to: :font_mono
            map "font_url", to: :font_url
          end
        end

        class Labels < Lutaml::Model::Serializable
          NAMES = %i[
            home documents all_documents contents on_this_page previous next
            search no_results skip_to_content not_found
          ].freeze

          attribute :home, :string
          attribute :documents, :string
          attribute :all_documents, :string
          attribute :contents, :string
          attribute :on_this_page, :string
          attribute :previous, :string
          attribute :next, :string
          attribute :search, :string
          attribute :no_results, :string
          attribute :skip_to_content, :string
          attribute :not_found, :string

          yaml do
            map "home", to: :home
            map "documents", to: :documents
            map "all_documents", to: :all_documents
            map "contents", to: :contents
            map "on_this_page", to: :on_this_page
            map "previous", to: :previous
            map "next", to: :next
            map "search", to: :search
            map "no_results", to: :no_results
            map "skip_to_content", to: :skip_to_content
            map "not_found", to: :not_found
          end

          json do
            map "home", to: :home
            map "documents", to: :documents
            map "all_documents", to: :all_documents
            map "contents", to: :contents
            map "on_this_page", to: :on_this_page
            map "previous", to: :previous
            map "next", to: :next
            map "search", to: :search
            map "no_results", to: :no_results
            map "skip_to_content", to: :skip_to_content
            map "not_found", to: :not_found
          end
        end

        class RouteDefaults < Lutaml::Model::Serializable
          HTML_EXTENSIONS = %w[html default drop indexify].freeze

          attribute :start_route, :string
          attribute :index_file, :string
          attribute :html_extension, :string
          attribute :trailing_slash, :boolean

          yaml do
            map "start_route", to: :start_route
            map "index_file", to: :index_file
            map "html_extension", to: :html_extension
            map "trailing_slash", to: :trailing_slash
          end

          json do
            map "start_route", to: :start_route
            map "index_file", to: :index_file
            map "html_extension", to: :html_extension
            map "trailing_slash", to: :trailing_slash
          end
        end

        class Social < Lutaml::Model::Serializable
          attribute :image, :string
          attribute :image_alt, :string
          attribute :open_graph_type, :string
          attribute :twitter_card, :string

          yaml do
            map "image", to: :image
            map "image_alt", to: :image_alt
            map "open_graph_type", to: :open_graph_type
            map "twitter_card", to: :twitter_card
          end

          json do
            map "image", to: :image
            map "image_alt", to: :image_alt
            map "open_graph_type", to: :open_graph_type
            map "twitter_card", to: :twitter_card
          end
        end

        class Metadata < Lutaml::Model::Serializable
          attribute :site_name, :string
          attribute :locale, :string
          attribute :publisher, :string
          attribute :keywords, :string, collection: true, default: -> { [] }
          attribute :color_scheme, :string
          attribute :social, Social

          yaml do
            map "site_name", to: :site_name
            map "locale", to: :locale
            map "publisher", to: :publisher
            map "keywords", to: :keywords
            map "color_scheme", to: :color_scheme
            map "social", to: :social
          end

          json do
            map "site_name", to: :site_name
            map "locale", to: :locale
            map "publisher", to: :publisher
            map "keywords", to: :keywords
            map "color_scheme", to: :color_scheme
            map "social", to: :social
          end
        end

        class Search < Lutaml::Model::Serializable
          attribute :enabled, :boolean
          attribute :placeholder, :string
          attribute :shortcut, :string
          attribute :minimum_query_length, :integer
          attribute :no_results, :string

          yaml do
            map "enabled", to: :enabled
            map "placeholder", to: :placeholder
            map "shortcut", to: :shortcut
            map "minimum_query_length", to: :minimum_query_length
            map "no_results", to: :no_results
          end

          json do
            map "enabled", to: :enabled
            map "placeholder", to: :placeholder
            map "shortcut", to: :shortcut
            map "minimum_query_length", to: :minimum_query_length
            map "no_results", to: :no_results
          end
        end

        class ThemeSettings < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :profile, :string
          attribute :stylesheet, :string
          attribute :stylesheet_source, :string
          attribute :default_mode, :string
          attribute :modes, :string, collection: true, default: -> { [] }

          yaml do
            map "name", to: :name
            map "profile", to: :profile
            map "stylesheet", to: :stylesheet
            map "stylesheet_source", to: :stylesheet_source
            map "default_mode", to: :default_mode
            map "modes", to: :modes
          end

          json do
            map "name", to: :name
            map "profile", to: :profile
            map "stylesheet", to: :stylesheet
            map "stylesheet_source", to: :stylesheet_source
            map "default_mode", to: :default_mode
            map "modes", to: :modes
          end
        end

        class Accessibility < Lutaml::Model::Serializable
          attribute :standard, :string
          attribute :skip_link, :boolean
          attribute :landmarks, :boolean
          attribute :focus_visible, :boolean
          attribute :reduced_motion, :boolean
          attribute :minimum_contrast_ratio, :float

          yaml do
            map "standard", to: :standard
            map "skip_link", to: :skip_link
            map "landmarks", to: :landmarks
            map "focus_visible", to: :focus_visible
            map "reduced_motion", to: :reduced_motion
            map "minimum_contrast_ratio", to: :minimum_contrast_ratio
          end

          json do
            map "standard", to: :standard
            map "skip_link", to: :skip_link
            map "landmarks", to: :landmarks
            map "focus_visible", to: :focus_visible
            map "reduced_motion", to: :reduced_motion
            map "minimum_contrast_ratio", to: :minimum_contrast_ratio
          end
        end

        class ProfileRefs < Lutaml::Model::Serializable
          NAMES = %i[
            config theme labels label_style pdf_stylesheet relaton_render
            stylesheet stylesheet_source copyright
          ].freeze

          attribute :config, :string
          attribute :theme, :string
          attribute :labels, :string
          attribute :label_style, :string
          attribute :pdf_stylesheet, :string
          attribute :relaton_render, :string
          attribute :stylesheet, :string
          attribute :stylesheet_source, :string
          attribute :copyright, :string

          yaml do
            map "config", to: :config
            map "theme", to: :theme
            map "labels", to: :labels
            map "label_style", to: :label_style
            map "pdf_stylesheet", to: :pdf_stylesheet
            map "relaton_render", to: :relaton_render
            map "stylesheet", to: :stylesheet
            map "stylesheet_source", to: :stylesheet_source
            map "copyright", to: :copyright
          end

          json do
            map "config", to: :config
            map "theme", to: :theme
            map "labels", to: :labels
            map "label_style", to: :label_style
            map "pdf_stylesheet", to: :pdf_stylesheet
            map "relaton_render", to: :relaton_render
            map "stylesheet", to: :stylesheet
            map "stylesheet_source", to: :stylesheet_source
            map "copyright", to: :copyright
          end
        end

        class PageProfiles < Lutaml::Model::Serializable
          NAMES = %i[document home].freeze

          attribute :document, :string
          attribute :home, :string

          yaml do
            map "document", to: :document
            map "home", to: :home
          end

          json do
            map "document", to: :document
            map "home", to: :home
          end
        end

        class ComponentProfiles < Lutaml::Model::Serializable
          NAMES = %i[cover intro header footer].freeze

          attribute :cover, :string
          attribute :intro, :string
          attribute :header, :string
          attribute :footer, :string

          yaml do
            map "cover", to: :cover
            map "intro", to: :intro
            map "header", to: :header
            map "footer", to: :footer
          end

          json do
            map "cover", to: :cover
            map "intro", to: :intro
            map "header", to: :header
            map "footer", to: :footer
          end
        end

        attribute :schema_version, :integer
        attribute :id, :string
        attribute :outputs, :string, collection: true, default: -> { [] }
        attribute :title, :string
        attribute :tagline, :string
        attribute :description, :string
        attribute :language, :string
        attribute :direction, :string
        attribute :brand, Brand
        attribute :palette, Palette
        attribute :typography, Typography
        attribute :labels, Labels
        attribute :route_defaults, RouteDefaults
        attribute :metadata, Metadata
        attribute :search, Search
        attribute :theme, ThemeSettings
        attribute :accessibility, Accessibility
        attribute :profiles, ProfileRefs
        attribute :page_profiles, PageProfiles
        attribute :component_profiles, ComponentProfiles

        # Where the profile file was read from and its content digest.
        # Not serialized: locality and provenance, not authored data.
        attr_accessor :source_dir, :source_path, :checksum

        yaml do
          map "schema_version", to: :schema_version
          map "id", to: :id
          map "outputs", to: :outputs
          map "title", to: :title
          map "tagline", to: :tagline
          map "description", to: :description
          map "language", to: :language
          map "direction", to: :direction
          map "brand", to: :brand
          map "palette", to: :palette
          map "typography", to: :typography
          map "labels", to: :labels
          map "route_defaults", to: :route_defaults
          map "metadata", to: :metadata
          map "search", to: :search
          map "theme", to: :theme
          map "accessibility", to: :accessibility
          map "profiles", to: :profiles
          map "page_profiles", to: :page_profiles
          map "component_profiles", to: :component_profiles
        end

        json do
          map "schema_version", to: :schema_version
          map "id", to: :id
          map "outputs", to: :outputs
          map "title", to: :title
          map "tagline", to: :tagline
          map "description", to: :description
          map "language", to: :language
          map "direction", to: :direction
          map "brand", to: :brand
          map "palette", to: :palette
          map "typography", to: :typography
          map "labels", to: :labels
          map "route_defaults", to: :route_defaults
          map "metadata", to: :metadata
          map "search", to: :search
          map "theme", to: :theme
          map "accessibility", to: :accessibility
          map "profiles", to: :profiles
          map "page_profiles", to: :page_profiles
          map "component_profiles", to: :component_profiles
        end

        # Resolve a reference declared in this profile relative to the
        # profile file's directory.
        def resolve_reference(reference)
          return nil if source_dir.to_s.empty?

          File.expand_path(reference.to_s, source_dir)
        end

        # File references declared by the profile, as [field, reference].
        def file_references
          refs = []
          collect_component_references(refs, "profiles", profiles,
                                       ProfileRefs::NAMES)
          collect_component_references(refs, "page_profiles", page_profiles,
                                       PageProfiles::NAMES)
          collect_component_references(refs, "component_profiles",
                                       component_profiles,
                                       ComponentProfiles::NAMES)
          add_reference(refs, "brand.logo.file", brand&.logo&.file)
          add_reference(refs, "metadata.social.image", metadata&.social&.image)
          add_reference(refs, "theme.profile", theme&.profile)
          add_reference(refs, "theme.stylesheet", theme&.stylesheet)
          add_reference(refs, "theme.stylesheet_source",
                        theme&.stylesheet_source)
          refs
        end

        # References that are emitted web assets, as [role, reference].
        def asset_references
          refs = []
          add_asset(refs, "logo", brand&.logo&.file)
          add_asset(refs, "social_image", metadata&.social&.image)
          stylesheet = theme&.stylesheet.to_s.strip
          if stylesheet.empty?
            stylesheet = profiles&.stylesheet.to_s.strip
          end
          add_asset(refs, "stylesheet", stylesheet)
          refs
        end

        def validate
          diagnostics = []
          check_css(diagnostics, palette, Palette::NAMES, "palette")
          check_css(diagnostics, typography, Typography::FONT_NAMES,
                    "typography")
          check_typography(diagnostics)
          check_route_defaults(diagnostics)
          check_theme(diagnostics)
          check_accessibility(diagnostics)
          diagnostics
        end

        private

        def collect_component_references(refs, prefix, component, names)
          return if component.nil?

          names.each do |name|
            add_reference(refs, "#{prefix}.#{name}",
                          component.public_send(name))
          end
        end

        def add_reference(refs, field, reference)
          text = reference.to_s.strip
          refs << [field, text] unless text.empty?
        end

        def add_asset(refs, role, reference)
          text = reference.to_s.strip
          refs << [role, text] unless text.empty?
        end

        def check_css(diagnostics, component, names, prefix)
          ProfileValueCheck.check_css_attributes(
            component, names, diagnostics, prefix: prefix
          )
        end

        def check_typography(diagnostics)
          url = typography&.font_url.to_s
          return if url.strip.empty? || ProfileValueCheck.font_url?(url)

          diagnostics << ProfileValueCheck.diagnostic(
            "invalid_profile_value",
            "Profile typography.font_url must be an http(s) URL",
            "typography.font_url",
            { "field" => "typography.font_url", "value" => url },
          )
        end

        def check_route_defaults(diagnostics)
          extension = route_defaults&.html_extension.to_s
          return if extension.strip.empty?
          return if RouteDefaults::HTML_EXTENSIONS.include?(extension)

          diagnostics << ProfileValueCheck.diagnostic(
            "invalid_profile_value",
            "Unknown route_defaults.html_extension '#{extension}'",
            "route_defaults.html_extension",
            {
              "field" => "route_defaults.html_extension",
              "value" => extension,
              "allowed" => RouteDefaults::HTML_EXTENSIONS,
            },
          )
        end

        def check_theme(diagnostics)
          return if theme.nil?

          mode = theme.default_mode.to_s
          if !mode.empty? && !ProfileValueCheck.token?(mode)
            diagnostics << ProfileValueCheck.diagnostic(
              "invalid_profile_value",
              "Profile theme.default_mode is not a safe mode token",
              "theme.default_mode",
              { "field" => "theme.default_mode", "value" => mode },
            )
          end
          theme.modes.each_with_index do |item, index|
            next if ProfileValueCheck.token?(item)

            diagnostics << ProfileValueCheck.diagnostic(
              "invalid_profile_value",
              "Profile theme mode '#{item}' is not a safe mode token",
              "theme.modes[#{index}]",
              { "field" => "theme.modes[#{index}]", "value" => item },
            )
          end
        end

        def check_accessibility(diagnostics)
          ratio = accessibility&.minimum_contrast_ratio
          return if ratio.nil? || ratio.to_f.between?(1, 21)

          diagnostics << ProfileValueCheck.diagnostic(
            "invalid_profile_value",
            "Profile accessibility.minimum_contrast_ratio must be between " \
            "1 and 21",
            "accessibility.minimum_contrast_ratio",
            {
              "field" => "accessibility.minimum_contrast_ratio",
              "value" => ratio,
            },
          )
        end
      end
    end
  end
end
