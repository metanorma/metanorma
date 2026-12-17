# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A typed, directed relation between two node references. Structural
      # relations (contains/spine) carry an order and are acyclic; reference,
      # derivation, attachment and lifecycle relations are typed edges.
      class Relation < Lutaml::Model::Serializable
        include HashDefaults

        STRUCTURAL_TYPES = %w[contains spine].freeze
        REFERENCE_TYPES = %w[xref cite normative-reference
                             references-schema-entity uses-concept
                             schema-use schema-reference].freeze
        DERIVATION_TYPES = %w[derived-from derivation].freeze
        ATTACHMENT_TYPES = %w[attachment-of attachment attaches].freeze
        LIFECYCLE_TYPES = %w[amends supersedes reaffirms alias-of].freeze

        attribute :type, :string
        attribute :from, :string
        attribute :to, :string
        attribute :order, :integer
        attribute :role, :string
        hash_attribute :metadata

        yaml do
          map "type", to: :type
          map "from", to: :from
          map "to", to: :to
          map "order", to: :order
          map "role", to: :role
          map "metadata", to: :metadata
        end

        json do
          map "type", to: :type
          map "from", to: :from
          map "to", to: :to
          map "order", to: :order
          map "role", to: :role
          map "metadata", to: :metadata
        end

        def structural?
          STRUCTURAL_TYPES.include?(type.to_s)
        end

        def reference?
          REFERENCE_TYPES.include?(type.to_s)
        end

        def derivation?
          DERIVATION_TYPES.include?(type.to_s)
        end

        def attachment?
          ATTACHMENT_TYPES.include?(type.to_s)
        end

        def lifecycle?
          LIFECYCLE_TYPES.include?(type.to_s)
        end

        def merge_key
          [type, from, to, order, role].map(&:to_s)
        end

        def same_relation?(other)
          merge_key == other.merge_key
        end
      end
    end
  end
end
