# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # An addressable information unit, independent of any output format.
      class InformationNode < Lutaml::Model::Serializable
        include HashDefaults

        KINDS = %w[publication edition part division section annex clause
                   publication-unit figure table term formula source note
                   example resource attachment schema schema-entity concept
                   amendment update-record change-manifest document].freeze

        attribute :id, :string
        attribute :kind, :string
        attribute :title, :string
        attribute :identity, Identity
        attribute :variant, Variant
        attribute :source_bindings, SourceBinding, collection: true,
                                                   default: -> { [] }
        attribute :payload, PayloadReference
        hash_attribute :metadata

        yaml do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "identity", to: :identity
          map "variant", to: :variant
          map "source_bindings", to: :source_bindings
          map "payload", to: :payload
          map "metadata", to: :metadata
        end

        json do
          map "id", to: :id
          map "kind", to: :kind
          map "title", to: :title
          map "identity", to: :identity
          map "variant", to: :variant
          map "source_bindings", to: :source_bindings
          map "payload", to: :payload
          map "metadata", to: :metadata
        end

        def canonical_id
          identity&.canonical || id
        end

        def aliases
          identity&.aliases || []
        end

        def provenance
          source_bindings
        end

        def content_hash
          identity&.content_hash
        end

        def variant_scope
          variant || Variant.new
        end

        def variant_key
          Variant.key_for(variant_scope)
        end

        def references
          [id, canonical_id, *aliases].compact.uniq
        end

        def matches_reference?(reference)
          return false if reference.nil?

          ref = reference.to_s
          !ref.empty? && references.include?(ref)
        end

        # Reads a (possibly dotted) key from node metadata.
        def metadata_value(key)
          return nil if metadata.nil? || key.nil?

          key.to_s.split(".").reduce(metadata) do |current, part|
            return nil unless current.is_a?(Hash)

            if current.key?(part)
              current[part]
            else
              current[part.to_sym]
            end
          end
        end
      end
    end
  end
end
