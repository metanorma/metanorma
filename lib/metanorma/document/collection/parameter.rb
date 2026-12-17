# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A typed declarative parameter with optional default and description.
      class Parameter < Lutaml::Model::Serializable
        attribute :name, :string
        attribute :value, :string
        attribute :default, :string
        attribute :type, :string, default: "string"
        attribute :description, :string

        yaml do
          map "name", to: :name
          map "value", to: :value
          map "default", to: :default
          map "type", to: :type
          map "description", to: :description
        end

        json do
          map "name", to: :name
          map "value", to: :value
          map "default", to: :default
          map "type", to: :type
          map "description", to: :description
        end
      end
    end
  end
end
