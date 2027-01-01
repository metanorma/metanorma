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
      # Per-Ractor caches of each model class's XML element rules and content
      # mapping: attach runs once per element of the built document (120k+
      # for the PDF Reference), and resolving the mapping through the
      # transformation registry and scanning its rule list per child was a
      # per-element cost. Mappings are class declarations, stable for the
      # process; the cache lives on the Ractor so worker Ractors never touch
      # main-Ractor state.
      RULES_CACHE_KEY = :__metanorma_ordered_children_rules__
      CONTENT_CACHE_KEY = :__metanorma_ordered_children_content__

      module_function

      def attach(parent, element_name, child)
        rule = element_rule(parent, element_name)
        definition = parent.class.attributes[rule.to]
        if definition.collection?
          append_collection(parent, rule.to, child)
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
        rule = content_mapping(parent) or
          raise ArgumentError, "#{parent.class} holds no text content"
        definition = parent.class.attributes[rule.to]
        if definition.collection?
          append_collection(parent, rule.to, text)
        else
          current = parent.public_send(rule.to)
          parent.public_send(
            "#{rule.to}=",
            current.nil? || current.to_s.empty? ? text : "#{current}#{text}",
          )
        end
        record(parent,
               Lutaml::Xml::Element.new("Text", "text", node_type: :text,
                                                       text_content: text.to_s))
        text
      end

      # Append to a collection attribute in place when the accessor hands
      # back the model's own mutable array (copying the array per child
      # made a parent with k children O(k^2) allocations); fall back to
      # the setter for frozen/default arrays.
      def append_collection(parent, attribute, child)
        current = parent.public_send(attribute)
        if current.is_a?(Array) && !current.frozen? &&
            current.equal?(parent.public_send(attribute))
          current << child
        else
          parent.public_send("#{attribute}=", Array(current) + [child])
        end
      end

      def element_rule(parent, element_name)
        rules = rule_cache[parent.class] ||= element_rules(parent.class)
        rules[element_name.to_s] or raise ArgumentError,
                    "#{parent.class} cannot contain #{element_name}"
      end

      def element_rules(klass)
        klass.mappings_for(:xml).elements.each_with_object({}) do |rule, map|
          name = rule.name.to_s
          map[name] = rule unless map.key?(name)
        end
      end

      def rule_cache
        Ractor.current[RULES_CACHE_KEY] ||= {}
      end

      def content_mapping(parent)
        cache = Ractor.current[CONTENT_CACHE_KEY] ||= {}
        return cache[parent.class] if cache.key?(parent.class)

        cache[parent.class] = parent.class.mappings_for(:xml).content_mapping
      end

      # Append in place: element_order is this model's own order array (nil
      # until the first child). Copying it per attach made a parent with k
      # children O(k²) array copies (2.5M element copies on the PDF
      # Reference model).
      def record(parent, entry)
        order = parent.element_order
        if order.is_a?(Array) && !order.frozen?
          order << entry
        else
          parent.element_order = Array(order) + [entry]
        end
      end
    end
  end
end
