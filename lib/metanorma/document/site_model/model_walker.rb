# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    class SiteModel
      # Attribute-keyed traversal of a typed document model subtree. Used to
      # locate payload models, index their anchors and find image elements
      # without copying or slicing the model.
      module ModelWalker
        module_function

        def each_node(model, skip: nil, &block)
          return enum_for(:each_node, model, skip: skip) unless block

          seen = {}.compare_by_identity
          stack = [model]
          names_cache = {}
          until stack.empty?
            node = stack.pop
            next unless node.is_a?(Lutaml::Model::Serializable)
            next if seen[node]

            seen[node] = true
            next if skip && skip.call(node)

            yield node
            names = names_cache[node.class] ||=
              WalkableAttributes.names(node.class)
            names.reverse_each do |attr|
              value = node.public_send(attr)
              if value.is_a?(Array)
                value.reverse_each do |child|
                  stack << child if child.is_a?(Lutaml::Model::Serializable)
                end
              elsif value.is_a?(Lutaml::Model::Serializable)
                stack << value
              end
            end
          end
          model
        end

        def each_child(model, &block)
          return enum_for(:each_child, model) unless block

          return unless model.is_a?(Lutaml::Model::Serializable)

          WalkableAttributes.names(model.class).each do |attr|
            value = model.public_send(attr)
            children_of(value).each(&block)
          end
        end

        # Bibliography entries deserialize to Relaton item data (the bibitem
        # serializer's model), not to a Lutaml::Model::Serializable node, so
        # each_child never reaches them. The node that owns the references
        # attribute carries them directly.
        def each_reference_item(model, &block)
          return enum_for(:each_reference_item, model) unless block

          each_node(model) do |node|
            reference_items(node).each(&block)
          end
        end

        def reference_items(node)
          return [] unless node.is_a?(Lutaml::Model::Serializable)
          return [] unless node.class.attributes.key?(:references)

          values_of(node.references).select do |value|
            reference_item?(value)
          end
        end

        def values_of(value)
          value.is_a?(Array) ? value : [value]
        end
        private_class_method :values_of

        def children_of(value)
          case value
          when Array
            value.grep(Lutaml::Model::Serializable)
          when Lutaml::Model::Serializable
            [value]
          else
            []
          end
        end

        def attribute(node, name)
          return reference_attribute(node, name) if reference_item?(node)

          return nil unless node.is_a?(Lutaml::Model::Serializable)
          return nil unless node.class.attributes.key?(name)

          value = node.public_send(name)
          return nil if value.is_a?(Lutaml::Model::Serializable)
          return nil if value.is_a?(Array)

          value
        end

        def reference_item?(node)
          node.is_a?(::Relaton::Bib::ItemData)
        end

        def reference_attribute(node, name)
          case name
          when :id then node.id
          when :anchor then reference_anchor(node)
          end
        end

        # The citation anchor is the presentation accessor the document
        # model adds to a Relaton item: ReferenceItemData on parse, the
        # ReferenceAnchor extension on construction.
        def reference_anchor(node)
          return nil unless node.is_a?(Metanorma::Document::ReferenceAnchor) ||
            node.is_a?(Metanorma::Document::ReferenceItemData)

          node.anchor
        end

        def root_model?(model)
          model.is_a?(Lutaml::Model::Serializable) &&
            model.class.attributes.key?(:bibdata)
        end

        def matches?(model, value)
          fragment = value.to_s
          return false if fragment.empty?

          [attribute(model, :id), attribute(model, :anchor)].any? do |key|
            !key.nil? && key.to_s == fragment
          end
        end

        def walk(node, seen, &block)
          return unless node.is_a?(Lutaml::Model::Serializable)
          return if seen[node]

          seen[node] = true
          yield node
          each_child(node) { |child| walk(child, seen, &block) }
        end
        private_class_method :walk
      end
    end
  end
end
