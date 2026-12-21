# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Stable identity of an information node: one canonical identifier,
      # alternate aliases that resolve to the same identity, and a content
      # hash that lets merges detect conflicting content.
      class Identity < Lutaml::Model::Serializable
        attribute :canonical, :string
        attribute :aliases, :string, collection: true, default: -> { [] }
        attribute :content_hash, :string

        yaml do
          map "canonical", to: :canonical
          map "aliases", to: :aliases
          map "content_hash", to: :content_hash
        end

        json do
          map "canonical", to: :canonical
          map "aliases", to: :aliases
          map "content_hash", to: :content_hash
        end

        def matches?(reference)
          return false if reference.nil?

          canonical == reference || aliases.include?(reference)
        end

        def all_references
          [canonical, *aliases].compact.uniq
        end
      end
    end
  end
end
