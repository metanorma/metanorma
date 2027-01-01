# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Bare URLs in a text run: the legacy front end's link-protection
          # preprocessor rewrites them into links before parsing, including
          # in bibliography reference text and structured annotation lines
          # the AsciiDoc CoreModel keeps as literal text.
          class BareLinks
            URL = %r{(?<![\p{Alnum}\\"])((?:https?|file|ftp|irc)://[^\s\[\]<>"`]+)}
            TRAILING = /[.,;:!?)\]]+\z/
            private_constant :URL, :TRAILING

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::LinkElement,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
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
              return unless node.is_a?(::Ceradoc::CoreModel::Block)
              return unless Array(node.children).empty?

              content = node.content.to_s
              return unless content.include?("://")

              original = ::Ceradoc::CoreModel::TextContent.new(text: content)
              original.source_line = node.source_line if node.source_line
              updated = split_text(original)
              return if updated.size == 1 && updated.first.equal?(original)

              node.children = updated
            end

            def split_text_children(children)
              previous = nil
              children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  original = child.text.to_s
                  pieces = split_text(child, previous)
                  previous = original[-1] unless original.empty?
                  pieces
                else
                  if child.is_a?(::Ceradoc::CoreModel::HardLineBreakElement)
                    previous = nil
                  else
                    text = sibling_text(child)
                    previous = text[-1] unless text.empty?
                  end
                  [child]
                end
              end
            end

            def sibling_text(node)
              if node.is_a?(::Ceradoc::CoreModel::InlineElement)
                nested = Array(node.children)
                return nested.map { |child| sibling_text(child) }.join unless
                  nested.empty?
                node.content.to_s
              else
                ""
              end
            end

            def split_text(node, previous = nil)
              text = node.text.to_s
              return [node] unless text.include?("://")

              result = []
              position = 0
              while (match = URL.match(text, position))
                if match.begin(0).zero? && blocked_previous?(previous)
                  position = 1
                  next
                end
                url = match[1].sub(TRAILING, "")
                if url.empty?
                  position = match.begin(0) + 1
                  next
                end
                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                link = ::Ceradoc::CoreModel::LinkElement.new(target: url)
                result << link
                position = match.begin(0) + url.length
                break if position <= match.begin(0)
              end
              return [node] if result.empty?

              tail = text[position..].to_s
              result << text_node(tail, node) unless tail.empty?
              result
            end

            def blocked_previous?(char)
              char && char.match?(/[\p{Alnum}\\"`]/)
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
