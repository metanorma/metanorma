# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Typed theme profile data (for example data/pdfa/theme.yaml): the
      # palette, typography, color roles, logo slots and template references
      # a site and document theme publishes. Data only; no code or
      # navigation/order lists.
      class ThemeProfile < Lutaml::Model::Serializable
        CSS_FIELDS = %i[
          primary accent accent_deep gradient primary_light accent_light
          warm warm_light header_background cover_background
          progress_bar_color note_border note_bg note_color example_border
          example_bg example_color admonition_border admonition_color
          footer_border_color cover_separator_color
        ].freeze
        FONT_FIELDS = %i[font_body font_sans font_mono].freeze

        class Logo < Lutaml::Model::Serializable
          attribute :publisher, :string
          attribute :use, :string
          attribute :style, :string
          attribute :file, :string

          yaml do
            map "publisher", to: :publisher
            map "use", to: :use
            map "style", to: :style
            map "file", to: :file
          end

          json do
            map "publisher", to: :publisher
            map "use", to: :use
            map "style", to: :style
            map "file", to: :file
          end
        end

        class LogoSlot < Lutaml::Model::Serializable
          attribute :slot, :string
          attribute :use, :string
          attribute :style, :string

          yaml do
            map "slot", to: :slot
            map "use", to: :use
            map "style", to: :style
          end

          json do
            map "slot", to: :slot
            map "use", to: :use
            map "style", to: :style
          end
        end

        attribute :primary, :string
        attribute :accent, :string
        attribute :accent_deep, :string
        attribute :gradient, :string
        attribute :primary_light, :string
        attribute :accent_light, :string
        attribute :warm, :string
        attribute :warm_light, :string
        attribute :font_body, :string
        attribute :font_sans, :string
        attribute :font_mono, :string
        attribute :font_url, :string
        attribute :header_background, :string
        attribute :cover_background, :string
        attribute :cover_before_bg, :string
        attribute :cover_after_bg, :string
        attribute :progress_bar_color, :string
        attribute :note_border, :string
        attribute :note_bg, :string
        attribute :note_color, :string
        attribute :example_border, :string
        attribute :example_bg, :string
        attribute :example_color, :string
        attribute :admonition_border, :string
        attribute :admonition_color, :string
        attribute :footer_border_color, :string
        attribute :cover_separator_color, :string
        attribute :publishers, :string, collection: true, default: -> { [] }
        attribute :publisher_name, :string
        attribute :logos, Logo, collection: true, default: -> { [] }
        attribute :logo_slots, LogoSlot, collection: true, default: -> { [] }
        attribute :preface_order, :string, collection: true, default: -> { [] }
        attribute :toc_filter_types, :string, collection: true,
                                              default: -> { [] }
        attribute :extends, :string
        attribute :cover_template, :string
        attribute :intro_template, :string
        attribute :boilerplate_placement, :string

        attr_accessor :source_dir, :source_path, :checksum

        yaml do
          map "primary", to: :primary
          map "accent", to: :accent
          map "accent_deep", to: :accent_deep
          map "gradient", to: :gradient
          map "primary_light", to: :primary_light
          map "accent_light", to: :accent_light
          map "warm", to: :warm
          map "warm_light", to: :warm_light
          map "font_body", to: :font_body
          map "font_sans", to: :font_sans
          map "font_mono", to: :font_mono
          map "font_url", to: :font_url
          map "header_background", to: :header_background
          map "cover_background", to: :cover_background
          map "cover_before_bg", to: :cover_before_bg
          map "cover_after_bg", to: :cover_after_bg
          map "progress_bar_color", to: :progress_bar_color
          map "note_border", to: :note_border
          map "note_bg", to: :note_bg
          map "note_color", to: :note_color
          map "example_border", to: :example_border
          map "example_bg", to: :example_bg
          map "example_color", to: :example_color
          map "admonition_border", to: :admonition_border
          map "admonition_color", to: :admonition_color
          map "footer_border_color", to: :footer_border_color
          map "cover_separator_color", to: :cover_separator_color
          map "publishers", to: :publishers
          map "publisher_name", to: :publisher_name
          map "logos", to: :logos
          map "logo_slots", to: :logo_slots
          map "preface_order", to: :preface_order
          map "toc_filter_types", to: :toc_filter_types
          map "extends", to: :extends
          map "cover_template", to: :cover_template
          map "intro_template", to: :intro_template
          map "boilerplate_placement", to: :boilerplate_placement
        end

        json do
          map "primary", to: :primary
          map "accent", to: :accent
          map "accent_deep", to: :accent_deep
          map "gradient", to: :gradient
          map "primary_light", to: :primary_light
          map "accent_light", to: :accent_light
          map "warm", to: :warm
          map "warm_light", to: :warm_light
          map "font_body", to: :font_body
          map "font_sans", to: :font_sans
          map "font_mono", to: :font_mono
          map "font_url", to: :font_url
          map "header_background", to: :header_background
          map "cover_background", to: :cover_background
          map "cover_before_bg", to: :cover_before_bg
          map "cover_after_bg", to: :cover_after_bg
          map "progress_bar_color", to: :progress_bar_color
          map "note_border", to: :note_border
          map "note_bg", to: :note_bg
          map "note_color", to: :note_color
          map "example_border", to: :example_border
          map "example_bg", to: :example_bg
          map "example_color", to: :example_color
          map "admonition_border", to: :admonition_border
          map "admonition_color", to: :admonition_color
          map "footer_border_color", to: :footer_border_color
          map "cover_separator_color", to: :cover_separator_color
          map "publishers", to: :publishers
          map "publisher_name", to: :publisher_name
          map "logos", to: :logos
          map "logo_slots", to: :logo_slots
          map "preface_order", to: :preface_order
          map "toc_filter_types", to: :toc_filter_types
          map "extends", to: :extends
          map "cover_template", to: :cover_template
          map "intro_template", to: :intro_template
          map "boilerplate_placement", to: :boilerplate_placement
        end

        def resolve_reference(reference)
          return nil if source_dir.to_s.empty?

          File.expand_path(reference.to_s, source_dir)
        end

        # Logo files declared by the theme, as [role, reference].
        def asset_references
          logos.filter_map do |logo|
            reference = logo.file.to_s.strip
            ["logo", reference] unless reference.empty?
          end
        end

        def file_references
          asset_references
        end

        def validate
          diagnostics = []
          ProfileValueCheck.check_css_attributes(
            self, CSS_FIELDS, diagnostics, prefix: "theme"
          )
          ProfileValueCheck.check_css_attributes(
            self, FONT_FIELDS, diagnostics, prefix: "theme"
          )
          url = font_url.to_s
          if !url.strip.empty? && !ProfileValueCheck.font_url?(url)
            diagnostics << ProfileValueCheck.diagnostic(
              "invalid_profile_value",
              "Theme font_url must be an http(s) URL",
              "theme.font_url",
              { "field" => "theme.font_url", "value" => url },
            )
          end
          diagnostics
        end
      end
    end
  end
end
