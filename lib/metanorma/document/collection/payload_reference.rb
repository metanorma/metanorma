# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Reference from a node to its payload in an existing model family
      # (document component, schema model, concept, bibliographic item,
      # identifier, asset).
      class PayloadReference < Lutaml::Model::Serializable
        include HashDefaults

        attribute :family, :string
        attribute :ref, :string
        attribute :media_type, :string
        attribute :digest, :string
        hash_attribute :metadata

        yaml do
          map "family", to: :family
          map "ref", to: :ref
          map "media_type", to: :media_type
          map "digest", to: :digest
          map "metadata", to: :metadata
        end

        json do
          map "family", to: :family
          map "ref", to: :ref
          map "media_type", to: :media_type
          map "digest", to: :digest
          map "metadata", to: :metadata
        end
      end
    end
  end
end
