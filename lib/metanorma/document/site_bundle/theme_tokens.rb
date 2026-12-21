# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # Theme tokens derived from a resolved site/theme profile: palette,
      # typography, default mode, stylesheet/logo output references and the
      # generated CSS custom properties. Consumed by the SPA runtime and the
      # static serializer.
      class ThemeTokens < Lutaml::Model::Serializable
        attribute :theme_name, :string
        attribute :profile_name, :string
        attribute :default_mode, :string
        attribute :modes, :string, collection: true, default: -> { [] }
        attribute :font_url, :string
        attribute :stylesheet, :string
        attribute :stylesheet_source, :string
        attribute :logo, :string
        attribute :logo_alt, :string
        attribute :palette, Collection::SiteProfile::Palette
        attribute :typography, Collection::SiteProfile::Typography
        attribute :css_variables, :hash, default: -> { {} }

        key_value do
          map "theme_name", to: :theme_name, render_nil: false
          map "profile_name", to: :profile_name, render_nil: false
          map "default_mode", to: :default_mode, render_nil: false
          map "modes", to: :modes, render_empty: true
          map "font_url", to: :font_url, render_nil: false
          map "stylesheet", to: :stylesheet, render_nil: false
          map "stylesheet_source", to: :stylesheet_source, render_nil: false
          map "logo", to: :logo, render_nil: false
          map "logo_alt", to: :logo_alt, render_nil: false
          map "palette", to: :palette, render_nil: false
          map "typography", to: :typography, render_nil: false
          map "css_variables", to: :css_variables, render_empty: true
        end
      end
    end
  end
end
