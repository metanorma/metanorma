# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A versioned reference to a theme or presentation profile asset.
      class ThemeProfileRef < Lutaml::Model::Serializable
        attribute :kind, :string
        attribute :name, :string
        attribute :version, :string
        attribute :checksum, :string

        key_value do
          map "kind", to: :kind
          map "name", to: :name
          map "version", to: :version, render_nil: false
          map "checksum", to: :checksum, render_nil: false
        end
      end
    end
  end
end
