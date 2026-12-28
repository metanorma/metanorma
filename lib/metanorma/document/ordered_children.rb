# frozen_string_literal: true

module Metanorma
  module Document
    # Attaching typed child models to a document model container.
    #
    # A document model declares its children as typed attributes (singular
    # or collections) under the element name each attribute holds. This
    # module attaches a child model to the attribute the element name
    # designates, recording the position in document order, and attaches
    # text runs to mixed-content models. Callers manipulate the Metanorma
    # document models only.
    module OrderedChildren
      module_function

      def attach(parent, element_name, child)
        rule = element_rule(parent, element_name)
        definition = parent.class.attributes[rule.to]
        if definition.collection?
          parent.public_send("#{rule.to}=",
                             Array(parent.public_send(rule.to)) + [child])
        elsif parent.public_send(rule.to)
          raise ArgumentError,
                "Repeated singular #{element_name} in #{parent.class}"
        else
          parent.public_send("#{rule.to}=", child)
        end
        record(parent,
               Lutaml::Xml::Element.new("Element", element_name.to_s,
                                                       node_type: :element))
        child
      end

      def attach_text(parent, text)
        rule = parent.class.mappings_for(:xml).content_mapping or
          raise ArgumentError, "#{parent.class} holds no text content"
        definition = parent.class.attributes[rule.to]
        if definition.collection?
          parent.public_send("#{rule.to}=",
                             Array(parent.public_send(rule.to)) + [text])
        else
          parent.public_send("#{rule.to}=",
                             "#{parent.public_send(rule.to)}#{text}")
        end
        record(parent,
               Lutaml::Xml::Element.new("Text", "text", node_type: :text,
                                                       text_content: text.to_s))
        text
      end

      def element_rule(parent, element_name)
        parent.class.mappings_for(:xml).elements.find do |rule|
          rule.name.to_s == element_name.to_s
        end or raise ArgumentError,
                    "#{parent.class} cannot contain #{element_name}"
      end

      def record(parent, entry)
        parent.element_order = Array(parent.element_order) + [entry]
      end
    end
  end
end
