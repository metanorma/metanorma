# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Constrained asterisk or underscore emphasis whose delimiters open
          # and close in different sibling inline runs: a multi-line
          # emphasis wrapping stems or index terms. The CoreModel keeps the
          # delimiters as literal text around the sibling runs; collect the
          # run span into one emphasis element spanning the nested runs.
          class EmphasisSpans
            SKIP_NODES = [
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::RawInlineElement,
              ::Ceradoc::CoreModel::LinkElement,
              ::Ceradoc::CoreModel::BoldElement,
              ::Ceradoc::CoreModel::ItalicElement,
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::ListingBlock,
              ::Ceradoc::CoreModel::LiteralBlock,
              ::Ceradoc::CoreModel::PassBlock,
              ::Ceradoc::CoreModel::StemBlock,
              ::Ceradoc::CoreModel::CommentBlock,
            ].freeze
            private_constant :SKIP_NODES

            MARKERS = {
              "*" => ::Ceradoc::CoreModel::BoldElement,
              "_" => ::Ceradoc::CoreModel::ItalicElement,
            }.freeze
            private_constant :MARKERS

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              walk(core, false, {}.compare_by_identity)
            end

            private

            def walk(node, skip, seen)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, skip, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              skip ||= SKIP_NODES.any? { |klass| node.is_a?(klass) }
              walk_attributes(node, skip, seen)
              walk_definition_item(node, skip, seen)
            end

            def walk_attributes(node, skip, seen)
              node.class.attributes.each_key do |name|

                value = node.public_send(name)
                if value.is_a?(Array)
                  updated = skip ? value : pair_spans(value)
                  node.public_send(:"#{name}=", updated) unless
                    updated.equal?(value)
                  walk(updated, skip, seen)
                elsif value.is_a?(Lutaml::Model::Serializable)
                  walk(value, skip, seen)
                end
              end
            end

            # A definition item keeps its term and definition runs outside
            # the model attributes.
            def walk_definition_item(node, skip, seen)
              return unless node.is_a?(::Ceradoc::CoreModel::DefinitionItem)

              %i[definition_children term_children].each do |accessor|
                children = Array(node.public_send(accessor))
                updated = skip ? children : pair_spans(children)
                node.public_send(:"#{accessor}=", updated) unless
                  updated.equal?(children)
                walk(updated, skip, seen)
              end
            end

            def pair_spans(children)
              return children unless children.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  marker_text?(child.text.to_s)
              end

              result = []
              changed = false
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    (opener = unmatched_opener(child.text.to_s))
                  marker, open_pos = opener
                  closer = find_closer(children, index, marker)
                  if closer
                    close_index, close_pos = closer
                    result.concat(span_nodes(children, index, close_index,
                                             close_pos, marker, open_pos))
                    changed = true
                    index = close_index + 1
                    next
                  end
                end
                result << child
                index += 1
              end
              changed ? result : children
            end

            # The first emphasis delimiter that opens a constrained span and
            # has no matching closer in the same text run: [marker, position].
            def unmatched_opener(text)
              return nil unless marker_text?(text)

              candidates = MARKERS.each_key.filter_map do |marker|
                position = 0
                while (position = text.index(marker, position))
                  if opener_at?(text, position, marker) &&
                      !closer_after?(text, position + 1, marker)
                    break [marker, position]
                  end
                  position += 1
                end
              end
              candidates.min_by { |_, position| position }
            end

            def marker_text?(text)
              text.include?("*") || text.include?("_")
            end

            def opener_at?(text, position, marker)
              previous = position.positive? ? text[position - 1] : nil
              return false if previous &&
                (previous == marker || previous == "\\" ||
                 previous.match?(/\p{Alnum}/))

              following = text[position + 1]
              return false if following.nil? || following.match?(/\s/) ||
                following == marker

              true
            end

            def closer_after?(text, start, marker)
              (start...text.length).any? do |position|
                closer_at?(text, position, marker)
              end
            end

            def closer_at?(text, position, marker)
              return false unless text[position] == marker
              return false if position.positive? &&
                text[position - 1] == "\\"
              return false if position > 1 && text[position - 2] == "\\"

              previous = position.positive? ? text[position - 1] : nil
              return false if previous.nil? || previous.match?(/\s/) ||
                previous == marker

              following = text[position + 1]
              following.nil? || !following.match?(/\p{Alnum}/)
            end

            # The earliest closer across the following sibling text runs;
            # nil when no sibling closes the span.
            def find_closer(children, index, marker)
              ((index + 1)...children.length).each do |cursor|
                child = children[cursor]
                next unless child.is_a?(::Ceradoc::CoreModel::TextContent)

                text = child.text.to_s
                (0...text.length).each do |position|
                  return [cursor, position] if closer_at?(text, position,
                                                           marker)
                end
              end
              nil
            end

            def span_nodes(children, open_index, close_index, close_pos,
                           marker, open_pos)
              opener = children[open_index]
              text = opener.text.to_s
              before = text[0...open_pos].to_s
              opener_rest = text[(open_pos + 1)..].to_s
              closing = children[close_index]
              close_text = closing.text.to_s
              close_before = close_text[0...close_pos].to_s
              close_after = close_text[(close_pos + 1)..].to_s

              nested = []
              unless opener_rest.empty?
                nested << text_node(opener_rest, opener)
              end
              nested.concat(children[(open_index + 1)...close_index])
              unless close_before.empty?
                nested << text_node(close_before, closing)
              end

              klass = MARKERS.fetch(marker)
              element = klass.new(children: nested)
              element.content =
                ::Ceradoc::CoreModel::InlineContent.text_of(nested)

              result = []
              result << text_node(before, opener) unless before.empty?
              result << element
              result << text_node(close_after, closing) unless close_after.empty?
              result
            end

            def text_node(text, original)
              node = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.source_line = original.source_line if
                original.respond_to?(:source_line) && original.source_line
              node
            end
          end
        end
      end
    end
  end
end
