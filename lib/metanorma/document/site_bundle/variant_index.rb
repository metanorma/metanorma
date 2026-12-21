# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A variant axis exposed by the SPA (for example edition or locale).
      class VariantIndex < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :label, :string
        attribute :values, VariantValue, collection: true, default: -> { [] }

        key_value do
          map "name", to: :name
          map "label", to: :label, render_nil: false
          map "values", to: :values, render_empty: true
        end
      end
    end
  end
end
