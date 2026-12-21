# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A source declaration in the static rendering configuration.
      class SourceConfig < Lutaml::Model::Serializable
        include HashDefaults

        attribute :name, :string
        attribute :adapter, :string
        attribute :root, :string
        attribute :url, :string
        attribute :ref, :string
        attribute :ref_patterns, :string, collection: true,
                                          default: -> { [] }
        attribute :start_paths, :string, collection: true,
                                         default: -> { [] }
        attribute :include_patterns, :string, collection: true,
                                              default: -> { [] }
        attribute :exclude_patterns, :string, collection: true,
                                              default: -> { [] }
        attribute :credentials_ref, :string
        hash_attribute :options

        yaml do
          map "name", to: :name
          map "adapter", to: :adapter
          map "root", to: :root
          map "url", to: :url
          map "ref", to: :ref
          map "ref_patterns", to: :ref_patterns
          map "start_paths", to: :start_paths
          map "include_patterns", to: :include_patterns
          map "exclude_patterns", to: :exclude_patterns
          map "credentials_ref", to: :credentials_ref
          map "options", to: :options
        end

        json do
          map "name", to: :name
          map "adapter", to: :adapter
          map "root", to: :root
          map "url", to: :url
          map "ref", to: :ref
          map "ref_patterns", to: :ref_patterns
          map "start_paths", to: :start_paths
          map "include_patterns", to: :include_patterns
          map "exclude_patterns", to: :exclude_patterns
          map "credentials_ref", to: :credentials_ref
          map "options", to: :options
        end
      end
    end
  end
end
