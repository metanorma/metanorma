# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Base class for a runtime-specific implementation of an operator
      # referenced by a platform-independent transform declaration. The
      # declaration stays code-free; implementations are registered by
      # name/version in a TransformRegistry.
      class TransformOperator
        class << self
          def operator_name(name = nil)
            @operator_name = name.to_s unless name.nil?
            @operator_name
          end

          def operator_version(version = nil)
            @operator_version = version.to_s unless version.nil?
            @operator_version
          end
        end

        def call(graph:, nodes:, parameters:, options: {})
          raise NotImplementedError,
                "#{self.class} must implement #call"
        end
      end

      # Typed result of a registered operator call.
      class TransformOperatorResult < Lutaml::Model::Serializable
        attribute :graph, Graph
        attribute :nodes, InformationNode, collection: true, default: -> { [] }
        attribute :diagnostics, Diagnostic, collection: true,
                                            default: -> { [] }

        yaml do
          map "graph", to: :graph
          map "nodes", to: :nodes
          map "diagnostics", to: :diagnostics
        end

        json do
          map "graph", to: :graph
          map "nodes", to: :nodes
          map "diagnostics", to: :diagnostics
        end
      end

      # Registry of typed transform operators by name + version.
      class TransformRegistry
        class << self
          def default
            @default ||= new
          end
        end

        attr_reader :operators

        def initialize
          @operators = {}
        end

        def register(operator_class, name: nil, version: nil)
          key = normalize_name(name || operator_class.operator_name)
          raise ArgumentError, "Operator has no name" if key.empty?

          version = normalize_version(version || operator_class.operator_version)
          @operators[[key, version]] = operator_class
          self
        end

        def fetch(name, version: nil)
          key = normalize_name(name)
          version = normalize_version(version)
          return @operators[[key, version]] if @operators.key?([key, version])

          matches = @operators.select { |(operator_name, _), _| operator_name == key }
          return nil if matches.empty?
          return matches.values.first if version.empty? && matches.length == 1

          nil
        end

        def names
          @operators.keys.map(&:first).uniq.sort
        end

        private

        def normalize_name(name)
          name.to_s.strip
        end

        def normalize_version(version)
          value = version.to_s.strip
          value.empty? ? "1" : value
        end
      end
    end
  end
end
