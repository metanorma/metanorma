# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # A read-only, collection-scoped view over a Graph. Nodes whose
      # collection metadata includes the configured collection are in scope;
      # structural traversal, identity resolution and outgoing links only
      # consider in-scope endpoints. The underlying graph and its node
      # objects are never mutated.
      #
      # Collection membership is read from either node metadata shape:
      # `metadata.collections` (array of names) or `metadata.collection`
      # (single name). When a node carries no membership metadata, the
      # graph-level `metadata.collection` / `metadata.collections` name (or
      # name list, when it is a list of strings) is used as a fallback.
      # Graphs with no collection membership metadata at all are left
      # unscoped.
      class GraphScope
        attr_reader :graph, :collection, :edition

        def initialize(graph, collection: nil, edition: nil)
          @graph = graph
          @collection = collection.to_s
          @edition = edition.to_s
          @in_scope_cache = {}.compare_by_identity
          @active = nil
          @nodes = nil
          @graph_collections = nil
          @resolve_all_cache = {}
          @resolve_cache = {}
          @parent_relation_cache = {}.compare_by_identity
          @parent_cache = {}.compare_by_identity
          @children_cache = {}.compare_by_identity
          @ancestors_cache = {}.compare_by_identity
          @root_cache = {}.compare_by_identity
          @level_cache = {}.compare_by_identity
          @numbering_cache = {}.compare_by_identity
          @address_cache = {}.compare_by_identity
          @outgoing_cache = {}.compare_by_identity
        end

        def active?
          return @active unless @active.nil?

          @active = !collection.empty? && collection_metadata_present?
        end

        def collection_metadata?(node)
          !node_collection_values(node).nil?
        end

        def in_scope?(node)
          return true unless active?
          return false if node.nil?

          return @in_scope_cache[node] if @in_scope_cache.key?(node)

          @in_scope_cache[node] = in_scope_node?(node)
        end

        def nodes
          @nodes ||= if active?
                       graph.nodes.select { |node| in_scope?(node) }
                     else
                       graph.nodes
                     end
        end

        def resolve_all(reference)
          return [] if reference.nil?

          ref = reference.to_s
          return [] if ref.empty?

          return @resolve_all_cache[ref] if @resolve_all_cache.key?(ref)

          @resolve_all_cache[ref] = graph.resolve_all(reference, scope: self)
        end

        def resolve(reference, variant: nil)
          return graph.resolve(reference, variant: variant, scope: self) if variant

          ref = reference.to_s
          return nil if ref.empty?

          return @resolve_cache[ref] if @resolve_cache.key?(ref)

          @resolve_cache[ref] = graph.resolve(reference, scope: self)
        end

        def find_node(reference, variant: nil)
          resolve(reference, variant: variant)
        end

        def node_by_id(id)
          graph.node_by_id(id, scope: self)
        end

        def nodes_of_kind(kind)
          graph.nodes_of_kind(kind, scope: self)
        end

        def nodes_with_identity(identity)
          graph.nodes_with_identity(identity, scope: self)
        end

        def same_node?(first, second)
          graph.same_node?(first, second)
        end

        def structural_parent_relation(node)
          cached_node(@parent_relation_cache, node) do
            graph.structural_parent_relation(node, scope: self)
          end
        end

        def structural_parent(node)
          cached_node(@parent_cache, node) do
            relation = structural_parent_relation(node)
            relation ? resolve_for_context(relation.from, node) : nil
          end
        end

        def structural_children(node)
          cached_node(@children_cache, node) do
            graph.structural_children(node, scope: self)
          end
        end

        def structural_roots
          graph.structural_roots(scope: self)
        end

        def ancestors_of(node)
          cached_node(@ancestors_cache, node) do
            chain = []
            visited = {}
            current = node
            loop do
              visited[node_key(current)] = true
              parent = structural_parent(current)
              break if parent.nil?

              key = node_key(parent)
              break if visited[key]

              chain.unshift(parent)
              current = parent
            end
            chain
          end
        end

        def structural_root(node)
          cached_node(@root_cache, node) do
            ancestors_of(node).first || node
          end
        end

        def level_of(node)
          cached_node(@level_cache, node) { ancestors_of(node).length }
        end

        def numbering_for(node)
          cached_node(@numbering_cache, node) do
            segments = []
            visited = {}
            current = node
            loop do
              key = node_key(current)
              break if visited[key]

              visited[key] = true
              relation = structural_parent_relation(current)
              break if relation.nil?

              parent = resolve_for_context(relation.from, current)
              break if parent.nil?

              segment = relation.order
              if segment.nil?
                siblings = structural_children(parent)
                index = siblings.index do |sibling|
                  same_node?(sibling, current)
                end
                break if index.nil?

                segment = index + 1
              end

              segments.unshift(segment)
              current = parent
            end
            segments.empty? ? nil : segments.join(".")
          end
        end

        def anchor_for(node)
          graph.anchor_for(node)
        end

        def address_for(node)
          cached_node(@address_cache, node) do
            root = structural_root(node)
            base = root.identity&.canonical.to_s
            base = anchor_for(root) if base.empty?
            if same_node?(root, node)
              base
            else
              "#{base}##{anchor_for(node)}"
            end
          end
        end

        def outgoing_relations(node)
          cached_node(@outgoing_cache, node) do
            graph.outgoing_relations(node, scope: self)
          end
        end

        def validate
          graph.validate
        end

        private

        def cached_node(cache, node)
          return cache[node] if cache.key?(node)

          cache[node] = yield
        end

        def resolve_for_context(reference, context_node)
          candidates = resolve_all(reference)
          return nil if candidates.empty?
          return candidates.first unless context_node

          candidates.find do |candidate|
            candidate.variant_key == context_node.variant_key
          end || candidates.first
        end

        def node_key(node)
          [node.id.to_s, node.canonical_id.to_s, node.variant_key]
        end

        def collection_metadata_present?
          Array(graph.nodes).any? { |node| collection_metadata?(node) } ||
            !graph_collections.empty?
        end

        def in_scope_node?(node)
          values = node_collection_values(node)
          values = graph_collections if values.nil?
          return false unless values.include?(@collection)
          return false unless edition_matches?(node)

          true
        end

        def node_collection_values(node)
          return nil if node.nil?

          collections = node.metadata_value("collections")
          return collections.map(&:to_s) if collections.is_a?(Array)

          single = node.metadata_value("collection")
          case single
          when String, Symbol
            value = single.to_s
            value.empty? ? nil : [value]
          when Array
            single.map(&:to_s)
          end
        end

        def graph_collections
          return @graph_collections unless @graph_collections.nil?

          @graph_collections = derived_graph_collections
        end

        def derived_graph_collections
          metadata = graph.metadata
          return [] unless metadata.is_a?(Hash)

          value = metadata_value(metadata, "collection") ||
            metadata_value(metadata, "collections")
          case value
          when String, Symbol
            text = value.to_s
            text.empty? ? [] : [text]
          when Array
            if value.all? { |item| item.is_a?(String) || item.is_a?(Symbol) }
              value.map(&:to_s)
            else
              []
            end
          else
            []
          end
        end

        def metadata_value(hash, key)
          return nil unless hash.is_a?(Hash)

          if hash.key?(key)
            hash[key]
          elsif hash.key?(key.to_sym)
            hash[key.to_sym]
          end
        end

        def edition_matches?(node)
          return true if edition.empty?
          return true unless node.kind.to_s == "edition"

          node_edition = node.metadata_value("edition").to_s
          node_edition = node.variant_scope.edition.to_s if node_edition.empty?
          node_edition.empty? || node_edition == edition
        end
      end
    end
  end
end
