# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The legacy quote repair around an index element: a text node
          # following an index and starting with a quote (and its trailing
          # punctuation, when a comma or full stop precedes the space) moves
          # that lead before the index, when the text before the index ends
          # in a non-space character. A visible index term keeps its text
          # before the index, so the macro becomes a visible text node plus
          # a concealed index carrying the same term.
          #
          # The legacy cleanup reads the following text through an XPath that
          # lands inside a stem's formatted MathML when the index carries one,
          # so a stem-bearing index never triggers the move.
          class QuoteIndexes
            INDEX_FORMATS = %w[index-visible index-concealed index-range].freeze
            QUOTE_LEAD = /\A(["'][[:punct:]]*)(\s|\Z)/.freeze
            private_constant :INDEX_FORMATS, :QUOTE_LEAD

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              walk(core)
            end

            private

            def walk(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                if value.is_a?(Array)
                  updated = rewrite(value)
                  node.public_send("#{name}=", updated) if updated
                  value.each { |child| walk(child, seen) }
                elsif value.is_a?(Lutaml::Model::Serializable)
                  walk(value, seen)
                end
              end
            end

            def rewrite(children)
              changed = false
              result = []
              index = 0
              while index < children.size
                child = children[index]
                following = children[index + 1]
                if index_element?(child) &&
                    following.is_a?(::Ceradoc::CoreModel::TextContent)
                  moved = move_quote(result, child, following)
                  if moved
                    result.concat(moved)
                    index += 2
                    changed = true
                    next
                  end
                end
                result << child
                index += 1
              end
              changed ? result : nil
            end

            def index_element?(node)
              node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                INDEX_FORMATS.include?(node.resolve_format_type)
            end

            def move_quote(result, node, following)
              text = following.text.to_s
              match = QUOTE_LEAD.match(text) or return nil
              return nil if contains_stem?(node)

              lead = match[1]
              format = node.resolve_format_type
              prev = preceding_text(result, node, format)
              return nil if prev.empty? || !prev.match?(/\S\z/)
              return nil if prev.end_with?('"') && text.start_with?('"')

              remainder = text[match.end(1)..].to_s
              if format == "index-visible"
                visible = visible_node(node, lead)
                node.format_type = "index-concealed"
                [visible, node, *remainder_node(remainder)]
              else
                append_lead(result, lead)
                [node, *remainder_node(remainder)]
              end
            end

            def append_lead(result, lead)
              last = result.last
              if last.is_a?(::Ceradoc::CoreModel::TextContent)
                last.text = "#{last.text}#{lead}"
              else
                result << ::Ceradoc::CoreModel::TextContent.new(text: lead)
              end
            end

            def remainder_node(text)
              text.empty? ? [] : [::Ceradoc::CoreModel::TextContent.new(text: text)]
            end

            def visible_node(node, lead)
              children = Array(node.children).dup
              if children.empty?
                ::Ceradoc::CoreModel::InlineElement.new(
                  format_type: "text",
                  content: "#{node.content}#{lead}",
                )
              else
                children << ::Ceradoc::CoreModel::TextContent.new(text: lead)
                ::Ceradoc::CoreModel::InlineElement.new(
                  format_type: "text",
                  content: node.content,
                  children: children,
                )
              end
            end

            def contains_stem?(node)
              case node
              when ::Ceradoc::CoreModel::StemElement
                true
              when ::Ceradoc::CoreModel::InlineElement
                children = Array(node.children)
                children = Array(node.nested_elements) if children.empty?
                children.any? { |child| contains_stem?(child) }
              else
                false
              end
            end

            def preceding_text(result, node, format)
              if format == "index-visible"
                text = flat_text(node)
                return text unless text.empty?
              end
              previous_result_text(result)
            end

            def previous_result_text(result)
              (result.size - 1).downto(0) do |index|
                child = result[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  return child.text.to_s
                end
                text = flat_text(child)
                return text unless text.empty?
              end
              ""
            end

            def flat_text(node)
              case node
              when ::Ceradoc::CoreModel::TextContent
                node.text.to_s
              when ::Ceradoc::CoreModel::StemElement
                node.content.to_s
              when ::Ceradoc::CoreModel::InlineElement
                children = Array(node.children)
                if children.empty?
                  node.content.to_s
                else
                  children.map { |child| flat_text(child) }.join
                end
              else
                ""
              end
            end
          end
        end
      end
    end
  end
end
