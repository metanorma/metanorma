# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Small adapter interface: a source adapter materializes a Graph from
      # one source shape (manifest, directory tree, git, bundle, legacy
      # collection manifest). Adapters own transport and source lowering.
      class SourceAdapter
        BUILTIN_NAMES = %w[manifest directory-tree collection-manifest
                           metanorma-collection-manifest
                           collection-graph].freeze

        class << self
          def registry
            @registry ||= {}
          end

          def register(name, adapter_class)
            registry[name.to_s] = adapter_class
          end

          def names
            (BUILTIN_NAMES + registry.keys).uniq
          end

          def for(name)
            key = name.to_s
            return registry[key] if registry.key?(key)

            case key
            when "manifest" then ManifestAdapter
            when "directory-tree" then DirectoryTreeAdapter
            when "collection-manifest", "metanorma-collection-manifest"
              CollectionManifestAdapter
            when "collection-graph" then GraphDocumentAdapter
            end
          end

          def adapter_name(name = nil)
            @adapter_name = name.to_s unless name.nil?
            @adapter_name
          end
        end

        attr_reader :root, :options

        def initialize(root:, options: {})
          @root = root
          @options = options || {}
        end

        def adapter_name
          self.class.adapter_name
        end

        def materialize
          raise NotImplementedError,
                "#{self.class} must implement #materialize"
        end
      end

      # Result of a source adapter materialization: the graph plus any
      # adapter or validation diagnostics.
      class SourceResult < Lutaml::Model::Serializable
        attribute :adapter, :string
        attribute :root, :string
        attribute :graph, Graph
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        yaml do
          map "adapter", to: :adapter
          map "root", to: :root
          map "graph", to: :graph
          map "diagnostics", to: :diagnostics
        end

        json do
          map "adapter", to: :adapter
          map "root", to: :root
          map "graph", to: :graph
          map "diagnostics", to: :diagnostics
        end

        def valid?
          diagnostics.none?(&:error?)
        end

        def errors
          diagnostics.select(&:error?)
        end

        def error_codes
          errors.map(&:code)
        end
      end
    end
  end
end
