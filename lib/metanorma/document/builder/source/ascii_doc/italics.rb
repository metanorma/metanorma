# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Constrained underscore emphasis the AsciiDoc CoreModel leaves as
          # literal text when the emphasised run itself contains underscores
          # (`_CIP4_Root_`, `_/CIP4_MediaColor ..._`): restore the italic
          # inline elements the legacy Asciidoctor front end parses.
          class Italics
            ITALIC = /(?<![\p{Alnum}\\<])_(?!_)(?=\S)(.+?)(?<=\S)_(?!_)(?!\p{Alnum})/m
            private_constant :ITALIC

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
              ::Ceradoc::CoreModel::LinkElement,
              ::Ceradoc::CoreModel::TermElement,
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
              node.class.attributes.each_key do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                if !skip && value.is_a?(Array) &&
                    value.any? { |item| item.is_a?(::Ceradoc::CoreModel::TextContent) }
                  updated = split_text_children(value)
                  node.public_send(:"#{name}=", updated) unless updated == value
                  walk(updated, skip, seen)
                elsif value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
                  walk(value, skip, seen)
                end
              end
              expand_content_node(node, skip)
            end

            def expand_content_node(node, skip)
              return if skip
              return unless node.is_a?(::Ceradoc::CoreModel::InlineElement)
              return unless Array(node.children).empty?

              content = node.content.to_s
              return unless content.include?("_")

              original = ::Ceradoc::CoreModel::TextContent.new(text: content)
              original.source_line = node.source_line if node.source_line
              updated = split_text(original)
              return if updated.size == 1 && updated.first.equal?(original)

              node.children = updated
              node.content =
                ::Ceradoc::CoreModel::InlineContent.text_of(updated)
            end

            def split_text_children(children)
              updated = children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  split_text(child)
                elsif child.is_a?(::Ceradoc::CoreModel::ItalicElement) &&
                    child.content.to_s != child.content.to_s.strip
                  [text_node("_#{child.content}_", child)]
                else
                  child
                end
              end
              repair_open_span_emphasis(updated)
              repair_emphasis_around_links(updated)
            end

            def repair_emphasis_around_links(children)
              result = []
              index = 0
              while index < children.length
                first = children[index]
                link = children[index + 1]
                last = children[index + 2]
                if first.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    link.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                    last.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    first.text.to_s.match?(/(?<!_)_\z/) &&
                    last.text.to_s.start_with?("_")
                  before = first.text.to_s.sub(/_\z/, "")
                  result << text_node(before, first) unless before.empty?
                  italic = ::Ceradoc::CoreModel::ItalicElement.new(
                    children: [link],
                  )
                  result << italic
                  rest = last.text.to_s.sub(/\A_/, "")
                  result << text_node(rest, last) unless rest.empty?
                  index += 3
                  next
                end
                result << first
                index += 1
              end
              result
            end

            def repair_open_span_emphasis(children)
              children.each_with_index do |child, index|
                next unless child.is_a?(::Ceradoc::CoreModel::SpanElement)
                next unless Array(child.children).empty?

                content = child.content.to_s
                next unless content.start_with?("_") &&
                  !content.end_with?("_")

                following = children[(index + 1)..].find do |node|
                  node.is_a?(::Ceradoc::CoreModel::TextContent)
                end
                next unless following && following.text.to_s.include?("_")

                italic = ::Ceradoc::CoreModel::ItalicElement.new(
                  content: content[1..].to_s,
                )
                child.children = [italic]
                child.content =
                  ::Ceradoc::CoreModel::InlineContent.text_of([italic])
                following.text = following.text.to_s.sub("_", "")
              end
              children
            end

            def split_text(node)
              text = node.text.to_s
              return [node] unless text.include?("_")

              result = []
              position = 0
              text.scan(ITALIC) do
                match = Regexp.last_match
                next if match.begin(0) < position

                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                italic = ::Ceradoc::CoreModel::ItalicElement.new(
                  content: match[1].to_s,
                )
                result << italic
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
