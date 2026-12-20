# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Reference to a registered extension package (adapter, transform,
      # validator, serializer) by name and version.
      class ExtensionReference < Lutaml::Model::Serializable
        include HashDefaults

        attribute :name, :string
        attribute :kind, :string
        attribute :version, :string
        hash_attribute :options

        yaml do
          map "name", to: :name
          map "kind", to: :kind
          map "version", to: :version
          map "options", to: :options
        end

        json do
          map "name", to: :name
          map "kind", to: :kind
          map "version", to: :version
          map "options", to: :options
        end
      end
    end
  end
end
