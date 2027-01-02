# frozen_string_literal: true

module Metanorma
  module Html
    module Renderers
      # Builds the reverse lookup `{ xml_element_name => attribute_name }`
      # from a node's xml mapping. Shared between walkers that iterate
      # element_order: InlineRenderer#walk_ordered (renders in document
      # order) and BaseRenderer#extract_plain_text (extracts text).
      #
      # Both walkers previously reimplemented this hash construction
      # inline; the construction is the genuinely-shared traversal
      # concern. Per-element handling (recursion, span emission, tab/br
      # spacing) differs and stays in each walker.
      module ElementOrderTraversal
        module_function

        # The map depends only on the model class's xml mapping, which is
        # immutable after class definition — cache one map per mapping
        # object instead of rebuilding it for every rendered node. The
        # main Ractor keeps the cache in the module ivar; a non-main
        # Ractor cannot read it, so it keeps its own in a Thread-local
        # slot.
        @cache = {}.compare_by_identity

        def element_to_attr_map(xml_mapping)
          element_order_cache[xml_mapping] ||= build_map(xml_mapping)
        end

        def element_order_cache
          if Ractor.current == Ractor.main
            @cache
          else
            Thread.current[:metanorma_html_element_order_cache] ||=
              {}.compare_by_identity
          end
        end

        # Test/benchmark hook: drop all memoized maps.
        def reset_cache!
          @cache.clear
          if Ractor.current == Ractor.main
            @cache
          else
            Thread.current[:metanorma_html_element_order_cache] = nil
          end
        end

        # The node's child objects in document order; none when the parse
        # recorded no order.
        def children(node)
          return [] unless node.is_a?(Lutaml::Model::Serializable)

          mapping = node.class.mappings_for(:xml, node.lutaml_register)
          return [] unless mapping

          attrs = element_to_attr_map(mapping)
          seen = Hash.new(0)
          Array(node.element_order).filter_map do |el|
            attr = el.element? && attrs[el.name] or next
            value = node.public_send(attr)
            next value unless value.is_a?(Array)

            value[(seen[attr] += 1) - 1]
          end
        end

        # Presentation-layer wrappers (fmt-title, fmt-name,
        # fmt-xref-label and the fmt-* spans isodoc generates) are
        # written on one line. A pretty-printed serialization pads them
        # with newline whitespace nodes between their segments — layout
        # noise, not content: emitting it turns the heading "2.7" into
        # "2 . 7". A bare single-line space is authored content
        # ("Clause 1") and stays.
        def layout_whitespace?(node, text)
          return false unless text.is_a?(String) && text.strip.empty?
          return false unless text.include?("\n")

          presentation_layer?(node)
        end

        def presentation_layer?(node)
          presentation_element?(node) ||
            (node.is_a?(Metanorma::Document::Components::Inline::SpanElement) &&
              node.class_attr.to_s.split.any? { |c| c.start_with?("fmt-") })
        end

        def presentation_element?(node)
          return false unless node.respond_to?(:lutaml_register) &&
            node.class.respond_to?(:mappings_for)

          mapping = node.class.mappings_for(:xml, node.lutaml_register)
          mapping&.root_element.to_s.start_with?("fmt-")
        end

        # The node's children in document order, text runs included, with
        # the class mapping's attribute lookup cached per mapping instead
        # of rebuilt on every node as the generic Lutaml iterator does.
        def each_mixed_content(node)
          return unless node.is_a?(Lutaml::Model::Serializable)
          return unless node.element_order && (node.mixed? || node.ordered?)

          mapping = node.class.mappings_for(:xml, node.lutaml_register)
          return unless mapping

          attrs = element_to_attr_map(mapping)
          indices = ::Hash.new(0)
          content_is_mixed = node.mixed?
          node.element_order.each do |el|
            if el.text?
              text = el.text_content
              if text && !text.empty? &&
                  (content_is_mixed || !text.strip.empty?)
                yield text
              end
            elsif el.element?
              attr = attrs[el.name] or next
              value = node.public_send(attr)
              obj = if value.is_a?(Array)
                      value[(indices[attr] += 1) - 1]
                    elsif value.is_a?(Lutaml::Model::Serializable)
                      indices[attr] += 1
                      indices[attr] == 1 ? value : nil
                    else
                      indices[attr] += 1
                      value
                    end
              yield obj unless obj.nil? ||
                (obj.is_a?(String) && obj.empty?)
            end
          end
          self
        end

        # Returns `{ xml_element_name => attr_name }` including both
        # symbol and string keys for each mapped element, so callers
        # can look up by either el.name form.
        def build_map(xml_mapping)
          {}.tap do |map|
            xml_mapping.mapping_elements_hash.each_value do |rule_or_array|
              Array(rule_or_array).each do |rule|
                map[rule.name] = rule.to
                map[rule.name.to_s] = rule.to if rule.name.is_a?(Symbol)
              end
            end
          end
        end
      end
    end
  end
end
