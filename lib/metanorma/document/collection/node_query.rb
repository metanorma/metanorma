# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Typed declarative query predicate over node fields or metadata.
      class Predicate < Lutaml::Model::Serializable
        OPERATORS = %w[eq ne in exists prefix contains].freeze

        attribute :field, :string
        attribute :operator, :string, default: "eq"
        attribute :value, :string
        attribute :values, :string, collection: true, default: -> { [] }

        yaml do
          map "field", to: :field
          map "operator", to: :operator
          map "value", to: :value
          map "values", to: :values
        end

        json do
          map "field", to: :field
          map "operator", to: :operator
          map "value", to: :value
          map "values", to: :values
        end

        def matches?(node)
          actual = NodeQuery.field_value(node, field)
          case operator.to_s
          when "eq"
            !actual.nil? && actual.to_s == value.to_s
          when "ne"
            actual.nil? ? !value.to_s.empty? : actual.to_s != value.to_s
          when "in"
            values.map(&:to_s).include?(actual.to_s)
          when "exists"
            !actual.nil? && !empty_value?(actual)
          when "prefix"
            !actual.nil? && actual.to_s.start_with?(value.to_s)
          when "contains"
            contains_value?(actual)
          else
            false
          end
        end

        private

        def empty_value?(value)
          value.respond_to?(:empty?) && value.empty?
        end

        def contains_value?(actual)
          if actual.is_a?(Array)
            actual.map(&:to_s).include?(value.to_s)
          else
            !actual.nil? && actual.to_s.include?(value.to_s)
          end
        end
      end

      # Declarative selection over a graph: kind, explicit identity set,
      # structural parent, hierarchy level/depth, variant fields, metadata
      # equality, and typed predicates. Produces Entry records carrying the
      # matching node plus derived context.
      class NodeQuery < Lutaml::Model::Serializable
        include HashDefaults

        VARIANT_FIELDS = %w[edition locale script language stage amendment
                            direction].freeze
        NODE_FIELDS = %w[id kind title slug canonical canonical_id
                         content_hash aliases identity.canonical
                         identity.content_hash].freeze

        attribute :kind, :string
        attribute :ids, :string, collection: true, default: -> { [] }
        attribute :parent, :string
        attribute :ancestor_kinds, :string, collection: true, default: -> { [] }
        attribute :level, :integer
        attribute :depth, :integer
        hash_attribute :metadata
        attribute :predicates, Predicate, collection: true, default: -> { [] }
        attribute :edition, :string
        attribute :locale, :string
        attribute :script, :string
        attribute :language, :string
        attribute :stage, :string
        attribute :amendment, :string
        attribute :direction, :string

        yaml do
          map "kind", to: :kind
          map "ids", to: :ids
          map "parent", to: :parent
          map "ancestor_kinds", to: :ancestor_kinds
          map "level", to: :level
          map "depth", to: :depth
          map "metadata", to: :metadata
          map "predicates", to: :predicates
          map "edition", to: :edition
          map "locale", to: :locale
          map "script", to: :script
          map "language", to: :language
          map "stage", to: :stage
          map "amendment", to: :amendment
          map "direction", to: :direction
        end

        json do
          map "kind", to: :kind
          map "ids", to: :ids
          map "parent", to: :parent
          map "ancestor_kinds", to: :ancestor_kinds
          map "level", to: :level
          map "depth", to: :depth
          map "metadata", to: :metadata
          map "predicates", to: :predicates
          map "edition", to: :edition
          map "locale", to: :locale
          map "script", to: :script
          map "language", to: :language
          map "stage", to: :stage
          map "amendment", to: :amendment
          map "direction", to: :direction
        end

        def self.supported_field?(field)
          name = field.to_s
          return true if name == "metadata" || name.start_with?("metadata.")
          return true if NODE_FIELDS.include?(name)

          variant_field = name.delete_prefix("variant.")
          VARIANT_FIELDS.include?(variant_field)
        end

        def self.field_value(node, field)
          return nil if node.nil? || field.nil?

          name = field.to_s
          if name.start_with?("metadata.")
            return node.metadata_value(name.delete_prefix("metadata."))
          end
          return node.metadata if name == "metadata"

          case name
          when "id" then node.id
          when "kind" then node.kind
          when "title" then node.title
          when "slug" then Graph.slug(node.id.to_s)
          when "canonical", "canonical_id",
               "identity.canonical"
            node.canonical_id
          when "content_hash", "identity.content_hash"
            node.content_hash
          when "aliases"
            node.aliases
          else
            variant_field = name.delete_prefix("variant.")
            if VARIANT_FIELDS.include?(variant_field)
              node.variant_scope.public_send(variant_field)
            end
          end
        end

        def select(graph, scope: nil)
          target = scope || graph
          target.nodes.filter_map do |node|
            next unless matches?(node, target)

            Entry.for_node(target, node)
          end
        end

        alias entries select

        def matches?(node, graph)
          return false if !kind.to_s.empty? && node.kind.to_s != kind.to_s
          return false unless ids_match?(node)
          return false unless variant_matches?(node)
          return false unless metadata_matches?(node)

          predicates_ok = predicates.all? do |predicate|
            predicate.matches?(node)
          end
          return false unless predicates_ok
          return false unless parent_matches?(node, graph)
          return false unless ancestor_kinds_match?(node, graph)
          return false if level && graph.level_of(node) != level
          return false if depth && graph.level_of(node) > depth

          true
        end

        def validate_structure
          diagnostics = predicates.filter_map do |predicate|
            predicate_diagnostic(predicate)
          end
          ValidationResult.new(diagnostics: diagnostics)
        end

        def validate(graph)
          diagnostics = validate_structure.diagnostics.dup
          diagnostics.concat(parent_diagnostics(graph))
          ValidationResult.new(diagnostics: diagnostics)
        end

        def variant_filter
          VARIANT_FIELDS.each_with_object({}) do |field, filter|
            value = public_send(field)
            filter[field] = value unless value.to_s.empty?
          end
        end

        private

        def predicate_diagnostic(predicate)
          if predicate.field.to_s.empty?
            invalid_predicate(predicate, "Predicate has no field",
                              "missing_field")
          elsif !self.class.supported_field?(predicate.field)
            invalid_predicate(
              predicate,
              "Unsupported predicate field '#{predicate.field}'",
              "unsupported_field",
            )
          elsif !Predicate::OPERATORS.include?(predicate.operator.to_s)
            invalid_predicate(
              predicate,
              "Unsupported predicate operator '#{predicate.operator}'",
              "unsupported_operator",
            )
          end
        end

        def invalid_predicate(predicate, message, reason)
          Diagnostic.new(
            code: "invalid_query_predicate",
            severity: "error",
            message: message,
            subject: predicate.field.to_s,
            details: {
              "field" => predicate.field.to_s,
              "operator" => predicate.operator.to_s,
              "reason" => reason,
            },
          )
        end

        def parent_diagnostics(graph)
          return [] if parent.to_s.empty?

          candidates = graph.resolve_all(parent)
          if candidates.empty?
            return [Diagnostic.new(
              code: "unresolved_query_parent",
              severity: "error",
              message: "Query parent '#{parent}' does not resolve to a node",
              subject: parent.to_s,
              details: { "parent" => parent.to_s },
            )]
          end
          return [] if candidates.length == 1
          return [] if graph.resolve(parent, variant: variant_filter)

          [Diagnostic.new(
            code: "ambiguous_query_parent",
            severity: "error",
            message: "Query parent '#{parent}' is ambiguous; bind a variant",
            subject: parent.to_s,
            details: {
              "parent" => parent.to_s,
              "candidates" => candidates.map(&:id),
            },
          )]
        end

        def ids_match?(node)
          return true if ids.empty?

          ids.any? { |reference| node.matches_reference?(reference) }
        end

        def variant_matches?(node)
          scope = node.variant_scope
          VARIANT_FIELDS.all? do |field|
            expected = public_send(field)
            expected.to_s.empty? ||
              scope.public_send(field).to_s == expected.to_s
          end
        end

        def metadata_matches?(node)
          (metadata || {}).all? do |key, expected|
            actual = node.metadata_value(key.to_s)
            if expected.nil?
              actual.nil?
            else
              !actual.nil? && actual.to_s == expected.to_s
            end
          end
        end

        def parent_matches?(node, graph)
          return true if parent.to_s.empty?

          parent_node = resolve_parent(graph)
          return false if parent_node.nil?

          actual = graph.structural_parent(node)
          !actual.nil? && graph.same_node?(actual, parent_node)
        end

        # Select entries by where they sit in the structural hierarchy: a node
        # matches when any of its structural ancestors has one of the declared
        # kinds (for example clause entries under section or part nodes).
        def ancestor_kinds_match?(node, graph)
          kinds = ancestor_kinds.map(&:to_s).reject(&:empty?)
          return true if kinds.empty?
          return false unless graph.respond_to?(:ancestors_of)

          graph.ancestors_of(node).any? do |ancestor|
            kinds.include?(ancestor.kind.to_s)
          end
        end

        def resolve_parent(graph)
          direct = graph.resolve(parent)
          return direct if direct

          graph.resolve(parent, variant: variant_filter)
        end
      end
    end
  end
end
