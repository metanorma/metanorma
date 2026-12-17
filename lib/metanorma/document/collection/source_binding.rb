# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Provenance of a node: where its content came from and how to find it
      # again in the source.
      class SourceBinding < Lutaml::Model::Serializable
        include HashDefaults

        attribute :adapter, :string
        attribute :root, :string
        attribute :path, :string
        attribute :locator, :string
        attribute :revision, :string
        attribute :line, :integer
        hash_attribute :metadata

        yaml do
          map "adapter", to: :adapter
          map "root", to: :root
          map "path", to: :path
          map "locator", to: :locator
          map "revision", to: :revision
          map "line", to: :line
          map "metadata", to: :metadata
        end

        json do
          map "adapter", to: :adapter
          map "root", to: :root
          map "path", to: :path
          map "locator", to: :locator
          map "revision", to: :revision
          map "line", to: :line
          map "metadata", to: :metadata
        end

        def key
          [adapter, root, path, locator, revision, line].map(&:to_s)
        end

        def same_binding?(other)
          key == other.key
        end
      end
    end
  end
end
