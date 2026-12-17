# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Attribute-keyed traversal of a typed document model subtree. Used to
      # locate payload models, index their anchors and find image elements
      # without copying or slicing the model.
      module ModelWalker
        module_function

        def each_node(model, &block)
          return enum_for(:each_node, model) unless block

          seen = {}.compare_by_identity
          walk(model, seen, &block)
        end

        def each_child(model, &block)
          return enum_for(:each_child, model) unless block

          return unless model.is_a?(Lutaml::Model::Serializable)

          model.class.attributes.each_key do |attr|
            value = model.public_send(attr)
            children_of(value).each(&block)
          end
        end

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
          return nil unless node.is_a?(Lutaml::Model::Serializable)
          return nil unless node.class.attributes.key?(name)

          value = node.public_send(name)
          return nil if value.is_a?(Lutaml::Model::Serializable)
          return nil if value.is_a?(Array)

          value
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
