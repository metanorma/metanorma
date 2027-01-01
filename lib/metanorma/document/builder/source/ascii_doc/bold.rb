# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Constrained asterisk emphasis the CoreModel leaves as literal text
          # in mixed table-cell runs and other inline sequences it only
          # partially parses (`*FENote*`, `*Single, isolated*`).
          class Bold
            BOLD = /(?<![\p{Alnum}\\*])\*(?!\*)(?=\S)([^*\n]+?)(?<=\S)\*(?!\*)(?!\p{Alnum})/
            private_constant :BOLD

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::BoldElement,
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
              WalkableAttributes.names(node.class).each do |name|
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
              return unless node.is_a?(::Ceradoc::CoreModel::InlineElement) ||
                node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
              return unless Array(node.children).empty?

              content = node.content.to_s
              return unless content.include?("*")

              original = ::Ceradoc::CoreModel::TextContent.new(text: content)
              original.source_line = node.source_line if node.source_line
              updated = split_text(original)
              return if updated.size == 1 && updated.first.equal?(original)

              node.children = updated
              if node.is_a?(::Ceradoc::CoreModel::InlineElement)
                node.content =
                  ::Ceradoc::CoreModel::InlineContent.text_of(updated)
              end
            end

            def split_text_children(children)
              children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  split_text(child)
                else
                  child
                end
              end
            end

            def split_text(node)
              text = node.text.to_s
              return [node] unless text.include?("*")

              result = []
              position = 0
              text.scan(BOLD) do
                match = Regexp.last_match
                next if match.begin(0) < position

                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                result << ::Ceradoc::CoreModel::BoldElement.new(
                  content: match[1].to_s,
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
