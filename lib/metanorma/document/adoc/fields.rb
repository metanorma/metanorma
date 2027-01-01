# frozen_string_literal: true

module Metanorma
  module Document
    module Adoc
      # Reads declared attribute values off a lutaml document-model node.
      #
      # Flavor models subclass the shared components, so the bridge asks a
      # node for the fields it actually declares instead of assuming the
      # concrete subclass; a field a model does not declare reads as nil.
      module Fields
        # Attributes that carry plain text runs on text-bearing nodes.
        TEXT_ATTRIBUTES = %i[text content value].freeze

        module_function

        def fetch(node, name)
          return nil unless node.is_a?(Lutaml::Model::Serializable)
          return nil unless node.class.attributes.key?(name)

          node.public_send(name)
        end

        def array(node, name)
          Array(fetch(node, name))
        end

        # The anchor an AsciiDoc anchor line (`[[id]]`) should carry: the
        # explicit anchor when the model has one, else its id.
        def anchor_id(node)
          anchor = fetch(node, :anchor)
          return anchor.to_s if anchor.is_a?(String) && !anchor.empty?

          id = fetch(node, :id)
          id.nil? || id.to_s.empty? ? nil : id.to_s
        end

        # Yields a node's own text runs and child nodes in document order.
        # Walks the recorded element order when the parse captured one;
        # falls back to declared attribute order for a model built in code.
        def each_child(node, &)
          return unless node.is_a?(Lutaml::Model::Serializable)

          if node.element_order.is_a?(Array) && !node.element_order.empty?
            node.each_mixed_content(&)
          else
            each_declared_child(node, &)
          end
        end

        def each_declared_child(node, &)
          node.class.attributes.each_key do |name|
            each_declared_value(name, node.public_send(name), &)
          end
        end

        def each_declared_value(name, value, &)
          case value
          when String
            yield value if TEXT_ATTRIBUTES.include?(name)
          when Array
            each_declared_model(value, &)
          when Lutaml::Model::Serializable
            yield value
          end
        end

        def each_declared_model(value, &)
          value.each do |item|
            yield item if item.is_a?(Lutaml::Model::Serializable)
          end
        end
        private_class_method :each_declared_child, :each_declared_value,
                             :each_declared_model
      end
    end
  end
end
