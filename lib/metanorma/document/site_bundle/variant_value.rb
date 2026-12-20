# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # One selectable value in a variant index (edition, locale, stage).
      class VariantValue < Lutaml::Model::Serializable
        attribute :value, :string
        attribute :label, :string
        attribute :route, :string
        attribute :default, :boolean, default: -> { false }
        attribute :prerelease, :boolean, default: -> { false }

        key_value do
          map "value", to: :value
          map "label", to: :label, render_nil: false
          map "route", to: :route, render_nil: false
          map "default", to: :default
          map "prerelease", to: :prerelease
        end
      end
    end
  end
end
