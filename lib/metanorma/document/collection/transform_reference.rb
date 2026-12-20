# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Reference from a static RenderingConfiguration to a transform
      # declaration file. The declaration stays platform-independent; the
      # reference only selects and parameterises it.
      class TransformReference < Lutaml::Model::Serializable
        include HashDefaults

        attribute :name, :string
        attribute :version, :string
        attribute :file, :string
        hash_attribute :parameters

        yaml do
          map "name", to: :name
          map "version", to: :version
          map "file", to: :file
          map "parameters", to: :parameters
        end

        json do
          map "name", to: :name
          map "version", to: :version
          map "file", to: :file
          map "parameters", to: :parameters
        end
      end
    end
  end
end
