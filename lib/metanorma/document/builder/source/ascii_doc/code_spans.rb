# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Inline code spans the AsciiDoc CoreModel leaves as literal backtick
          # text when the span content is a URL or a term name the core
          # parser does not recognise as monospace.
          class CodeSpans
            CODE = /`([^`\n]+)`/
            URL = %r{\A(?:https?|file|ftp|irc)://[^\s\[\]<>`"]+\z}
            private_constant :CODE, :URL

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
              return unless content.include?("`")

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
              collapsed = collapse_open_backticks(children)
              split = collapsed.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  split_text(child)
                else
                  child
                end
              end
              collapse_cross_spans(split)
            end

            # A backtick span the parser split around an inline node (a
            # bare URL the parser linked inside the span): the opening
            # backtick is an unmatched text run, the closing backtick sits
            # in a later text run, with inline nodes between.
            def collapse_open_backticks(children)
              result = []
              work = children.dup
              until work.empty?
                child = work.shift
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = child.text.to_s
                  open_at = text.index("`")
                  if open_at && text.index("`", open_at + 1).nil?
                    closing = work.index do |node|
                      node.is_a?(::Ceradoc::CoreModel::TextContent) &&
                        node.text.to_s.include?("`")
                    end
                    if closing
                      before = text[0...open_at]
                      result << text_node(before, child) unless before.empty?
                      inner = []
                      tail = text[(open_at + 1)..].to_s
                      inner << text_node(tail, child) unless tail.empty?
                      work[0...closing].each do |node|
                        inner << monospace_inner_node(node)
                      end
                      closing_node = work[closing]
                      close_text = closing_node.text.to_s
                      close_at = close_text.index("`")
                      inside = close_text[0...close_at]
                      inner << text_node(inside, closing_node) unless
                        inside.empty?
                      result << monospace_from_children(inner)
                      after = close_text[(close_at + 1)..].to_s
                      remaining = work[(closing + 1)..].to_a
                      work = after.empty? ? remaining : [text_node(after, closing_node)] + remaining
                      next
                    end
                  end
                end
                result << child
              end
              result
            end

            def monospace_inner_node(node)
              if node.is_a?(::Ceradoc::CoreModel::LinkElement)
                target = node.target.to_s
                content = node.content.to_s
                content = target if content.empty? || content == target
                ::Ceradoc::CoreModel::TextContent.new(text: content)
              else
                node
              end
            end

            def monospace_from_children(inner)
              if inner.size == 1 &&
                  inner.first.is_a?(::Ceradoc::CoreModel::TextContent)
                text = inner.first.text.to_s
                if URL.match?(text)
                  return ::Ceradoc::CoreModel::MonospaceElement.new(
                    children: [::Ceradoc::CoreModel::LinkElement.new(
                      target: text,
                    )],
                  )
                end
                ::Ceradoc::CoreModel::MonospaceElement.new(content: text)
              else
                ::Ceradoc::CoreModel::MonospaceElement.new(children: inner)
              end
            end

            # Ceradoc can split a backtick span across adjacent TextContent
            # runs (the opening backtick at the end of one run, the content
            # in the next, the closing backtick at the start of a third).
            def collapse_cross_spans(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    child.text.to_s =~ /(?<!`)`(\\?)\z/
                  escaped = Regexp.last_match(1) == "\\"
                  opening = Regexp.last_match
                  closing = find_closing_backtick(children, index + 1)
                  if closing
                    before = child.text.to_s[0...opening.begin(0)]
                    result << text_node(before, child) unless before.empty?
                    inner = children[(index + 1)...closing]
                    result << cross_span_node(inner, child, escaped)
                    tail_node = children[closing]
                    tail = tail_node.text.to_s.sub(/\A`/, "")
                    result << text_node(tail, tail_node) unless tail.empty?
                    index = closing + 1
                    next
                  end
                end
                result << child
                index += 1
              end
              result
            end

            def find_closing_backtick(children, start)
              cursor = start
              while cursor < children.length
                node = children[cursor]
                if node.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    node.text.to_s.start_with?("`")
                  return cursor
                end
                cursor += 1
              end
              nil
            end

            def cross_span_node(inner, source, escaped = false)
              inner = [::Ceradoc::CoreModel::TextContent.new(
                text: "", source_line: source.source_line,
              )] if inner.empty?
              if inner.size == 1 &&
                  inner.first.is_a?(::Ceradoc::CoreModel::TextContent)
                text = inner.first.text.to_s
                return code_span(text) if !escaped && URL.match?(text)
                if escaped || text.start_with?("\\")
                  stripped = escaped ? text : text[1..].to_s
                  return ::Ceradoc::CoreModel::MonospaceElement.new(
                    content: stripped,
                  )
                end
                return ::Ceradoc::CoreModel::MonospaceElement.new(
                  content: text,
                )
              end
              ::Ceradoc::CoreModel::MonospaceElement.new(children: inner)
            end

            def split_text(node)
              text = node.text.to_s
              return [node] unless text.include?("`")

              result = []
              position = 0
              text.scan(CODE) do
                match = Regexp.last_match
                next if match.begin(0) < position
                start = match.begin(0)
                if start.positive? &&
                    ['"', "'", "\u201c", "\u2018"].include?(text[start - 1])
                  next
                end

                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                result << code_span(match[1].to_s)
                position = match.end(0)
              end
              return [node] if result.empty?

              tail = text[position..].to_s
              result << text_node(tail, node) unless tail.empty?
              result
            end

            def code_span(inner)
              if inner.start_with?("\\")
                ::Ceradoc::CoreModel::MonospaceElement.new(
                  content: inner[1..].to_s,
                )
              elsif URL.match?(inner)
                ::Ceradoc::CoreModel::MonospaceElement.new(
                  children: [::Ceradoc::CoreModel::LinkElement.new(target: inner)],
                )
              else
                ::Ceradoc::CoreModel::MonospaceElement.new(content: inner)
              end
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
