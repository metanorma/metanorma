# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The `identifier:[...]` inline macro: the legacy front end
          # renders its bracketed content as an <identifier> element;
          # the AsciiDoc CoreModel leaves the macro as literal text
          # around whatever markup it parses inside the brackets.
          class IdentifierMacros
            MACRO = /identifier:\[([^\]]*)\]/.freeze
            private_constant :MACRO

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
              ::Ceradoc::CoreModel::SourceBlock,
              ::Ceradoc::CoreModel::ListingBlock,
              ::Ceradoc::CoreModel::LiteralBlock,
            ].freeze
            private_constant :SKIP_NODES

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              walk(core, false)
            end

            private

            def walk(node, skip, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, skip, seen) }
                return
              end
              return unless node.is_a?(Lutaml::Model::Serializable)

              skip ||= SKIP_NODES.any? { |klass| node.is_a?(klass) }
              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                if !skip && value.is_a?(Array) &&
                    value.any? { |item| item.is_a?(::Ceradoc::CoreModel::TextContent) }
                  updated = split_children(value)
                  node.public_send(:"#{name}=", updated) unless updated == value
                  walk(updated, skip, seen)
                elsif value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
                  walk(value, skip, seen)
                end
              end
            end

            def split_children(children)
              merged = children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  split_text(child)
                else
                  child
                end
              end
              merge_identifier_spans(merged)
            end

            def merge_identifier_spans(children)
              result = []
              index = 0
              while index < children.length
                node = children[index]
                if node.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    node.text.to_s =~ /(.*)(identifier:\[)\z/m &&
                    index + 2 < children.length &&
                    children[index + 2].is_a?(::Ceradoc::CoreModel::TextContent) &&
                    children[index + 2].text.to_s.start_with?("]")
                  before = Regexp.last_match(1)
                  result << text_node(before, node) unless before.empty?
                  inner = children[index + 1]
                  result << ::Ceradoc::CoreModel::InlineElement.new(
                    format_type: "identifier",
                    content: identifier_inner_text(inner),
                  )
                  tail = children[index + 2].text.to_s.sub(/\A\]/, "")
                  result << text_node(tail, children[index + 2]) unless tail.empty?
                  index += 3
                  next
                end
                result << node
                index += 1
              end
              result
            end

            def identifier_inner_text(node)
              if node.is_a?(::Ceradoc::CoreModel::LinkElement)
                node.target.to_s
              elsif node.is_a?(::Ceradoc::CoreModel::TextContent)
                node.text.to_s
              else
                node.content.to_s
              end
            end

            def split_text(node)
              text = node.text.to_s
              return [node] unless text.include?("identifier:[")

              result = []
              position = 0
              while (match = MACRO.match(text, position))
                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                result << ::Ceradoc::CoreModel::InlineElement.new(
                  format_type: "identifier", content: match[1].to_s,
                )
                position = match.end(0)
              end
              return [node] if result.empty?

              tail = text[position..].to_s
              result << text_node(tail, node) unless tail.empty?
              result
            end

            def text_node(text, original)
              node = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.source_line = original.source_line if original.source_line
              node
            end
          end
        end
      end
    end
  end
end
