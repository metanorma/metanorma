# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Reference to a named, versioned profile used by an output.
      class ProfileReference < Lutaml::Model::Serializable
        include HashDefaults

        attribute :name, :string
        attribute :kind, :string
        attribute :version, :string
        attribute :source, :string
        hash_attribute :options

        yaml do
          map "name", to: :name
          map "kind", to: :kind
          map "version", to: :version
          map "source", to: :source
          map "options", to: :options
        end

        json do
          map "name", to: :name
          map "kind", to: :kind
          map "version", to: :version
          map "source", to: :source
          map "options", to: :options
        end
      end
    end
  end
end
