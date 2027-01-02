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
              return if node.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                !explicit_link_label?(node)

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

            # Only an explicit link label carries AsciiDoc markup; a bare
            # URL's content is its target and is never emphasized.
            def explicit_link_label?(node)
              content = node.content.to_s
              target = node.target.to_s
              !content.empty? && content != target &&
                content != target.sub(/\Amailto:/, "")
            end

            def split_text_children(children)
              return children unless children.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.include?("*")
              end

              updated = children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  split_text(child)
                else
                  child
                end
              end
              wrap_delimiter_runs(updated)
            end

            # Constrained emphasis whose delimiters flank inline elements
            # (a bare URL link, a stem, a monospace span) rather than text:
            # the text scan above never sees the pair because the split
            # placed the markers in separate text runs.
            def wrap_delimiter_runs(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  open_at = opening_marker_index(child.text.to_s, children, index)
                  if open_at
                    closing = closing_marker_child(children, index)
                    if closing
                      before_text, inner_head =
                        split_opening_marker(child.text.to_s, open_at)
                      result << text_node(before_text, child) unless
                        before_text.empty?
                      bold = ::Ceradoc::CoreModel::BoldElement.new
                      inner = children_inner(
                        inner_head, child, children, index, closing
                      )
                      bold.children = inner
                      result << bold
                      close_index, close_at = closing
                      _inner_tail, after_text =
                        split_closing_marker(
                          children[close_index].text.to_s, close_at
                        )
                      unless after_text.empty?
                        result << text_node(after_text,
                                            children[close_index])
                      end
                      index = close_index + 1
                      next
                    end
                  end
                end
                result << child
                index += 1
              end
              result
            end

            def opening_marker_index(text, children, index)
              match = /(?<![\p{Alnum}\\*])\*(?!\*)(?=\S)/.match(text)
              return match.begin(0) if match
              return nil unless text.match?(/(?<![\p{Alnum}\\*])\*(?!\*)\z/)

              following = children[index + 1]
              return nil unless following.is_a?(::Lutaml::Model::Serializable)
              return nil if line_break_element?(following)

              text.length - 1
            end

            def closing_marker_child(children, from)
              index = from + 1
              while index < children.length
                child = children[index]
                return nil if line_break_element?(child)
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = child.text.to_s
                  match = /(?<=\S)\*(?!\*)(?!\p{Alnum})/.match(text)
                  if match
                    return [index, match.begin(0)]
                  end
                  if text.match?(/\A\*(?!\*)(?!\p{Alnum})/) &&
                      preceding_content?(children, index)
                    return [index, 0]
                  end
                  return nil if text.include?("*")
                end
                index += 1
              end
              nil
            end

            def split_opening_marker(text, index)
              [text[0...index], text[(index + 1)..].to_s]
            end

            def split_closing_marker(text, index)
              [text[0...index], text[(index + 1)..].to_s]
            end

            def children_inner(inner_head, opener, children, index, closing)
              close_index, close_at = closing
              inner = []
              unless inner_head.empty?
                inner << text_node(inner_head, opener)
              end
              inner.concat(children[(index + 1)...close_index])
              close_text = children[close_index].text.to_s
              inner_tail = close_text[0...close_at]
              unless inner_tail.empty?
                inner << text_node(inner_tail, children[close_index])
              end
              inner
            end

            def line_break_element?(node)
              node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                %w[hard_line_break line_break].include?(
                  node.resolve_format_type,
                )
            end

            def preceding_content?(children, index)
              (index - 1).downto(0) do |i|
                previous = children[i]
                if previous.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = previous.text.to_s
                  return true unless text.empty? || text.match?(/\A\s+\z/)
                  next
                end
                return true if previous.is_a?(::Lutaml::Model::Serializable) &&
                  !line_break_element?(previous)
              end
              false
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
