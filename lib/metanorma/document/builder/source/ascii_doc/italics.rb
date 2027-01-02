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

            def self.wrap_links(core)
              new.wrap_links(core)
              core
            end

            def apply(core)
              walk(core, false)
            end

            def wrap_links(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| wrap_links(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                WalkableAttributes.names(node.class).each do |name|

                  value = node.public_send(name)
                  if value.is_a?(Array)
                    if value.any? { |c| c.is_a?(::Ceradoc::CoreModel::LinkElement) } &&
                        value.any? { |c| c.is_a?(::Ceradoc::CoreModel::TextContent) }
                      updated = repair_emphasis_around_links(value)
                      node.public_send(:"#{name}=", updated) unless updated == value
                      wrap_links(updated, seen)
                    else
                      wrap_links(value, seen)
                    end
                  elsif value.is_a?(Lutaml::Model::Serializable)
                    wrap_links(value, seen)
                  end
                end
              end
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
              return unless node.is_a?(::Ceradoc::CoreModel::InlineElement)
              return unless Array(node.children).empty?
              return if node.is_a?(::Ceradoc::CoreModel::LinkElement) &&
                !explicit_link_label?(node)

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

            # Only an explicit link label carries AsciiDoc markup; a bare
            # URL's content is its target and is never emphasized.
            def explicit_link_label?(node)
              content = node.content.to_s
              target = node.target.to_s
              !content.empty? && content != target &&
                content != target.sub(/\Amailto:/, "")
            end

            def split_text_children(children)
              unless children.any? do |child|
                (child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.include?("_")) ||
                  child.is_a?(::Ceradoc::CoreModel::ItalicElement)
              end
                return children
              end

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
              repair_invalid_emphasis_boundaries(updated)
              repair_emphasis_across_children(updated)
            end

            # Constrained italic emphasis whose delimiters flank an inline
            # element (a monospace span, a link): the text scan never sees
            # the pair because the split placed the markers in separate
            # text runs.
            def repair_emphasis_across_children(children)
              result = []
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  open_at = opening_marker_index(
                    child.text.to_s, children, index
                  )
                  if open_at
                    closing = closing_marker_child(children, index)
                    if closing
                      text = child.text.to_s
                      before_text = text[0...open_at]
                      inner_head = text[(open_at + 1)..].to_s
                      result << text_node(before_text, child) unless
                        before_text.empty?
                      italic = ::Ceradoc::CoreModel::ItalicElement.new
                      inner = []
                      inner << text_node(inner_head, child) unless
                        inner_head.empty?
                      close_index, close_at = closing
                      inner.concat(children[(index + 1)...close_index])
                      close_text = children[close_index].text.to_s
                      inner_tail = close_text[0...close_at]
                      inner << text_node(inner_tail, children[close_index]) unless
                        inner_tail.empty?
                      italic.children = inner
                      result << italic
                      after_text = close_text[(close_at + 1)..].to_s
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
              match = /(?<![\p{Alnum}\\<])_(?!_)(?=\S)/.match(text)
              return match.begin(0) if match
              return nil unless
                text.match?(/(?<![\p{Alnum}\\<])_(?!_)\z/)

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
                  match = /(?<=\S)_(?!_)(?!\p{Alnum})/.match(text)
                  return [index, match.begin(0)] if match
                  if text.match?(/\A_(?!_)(?!\p{Alnum})/) &&
                      preceding_content?(children, index)
                    return [index, 0]
                  end
                  return nil if text.include?("_")
                end
                index += 1
              end
              nil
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

            def repair_invalid_emphasis_boundaries(children)
              children.each_with_index.map do |child, index|
                if child.is_a?(::Ceradoc::CoreModel::ItalicElement) &&
                    index.positive? && index + 1 < children.length
                  previous = children[index - 1]
                  following = children[index + 1]
                  if previous.is_a?(::Ceradoc::CoreModel::TextContent) &&
                      following.is_a?(::Ceradoc::CoreModel::TextContent) &&
                      previous.text.to_s.end_with?("<") &&
                      following.text.to_s.start_with?(">")
                    text_node("_#{child.content}_", child)
                  else
                    child
                  end
                else
                  child
                end
              end
            end

            def repair_emphasis_around_links(children)
              result = []
              index = 0
              while index < children.length
                first = children[index]
                if first.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    first.text.to_s.match?(/(?<!_)_\z/)
                  link_index = next_nonempty_child(children, index + 1)
                  link = link_index && children[link_index]
                  if link.is_a?(::Ceradoc::CoreModel::LinkElement)
                    last_index = next_nonempty_child(children, link_index + 1)
                    last = last_index && children[last_index]
                    if last.is_a?(::Ceradoc::CoreModel::TextContent) &&
                        last.text.to_s.start_with?("_")
                      before = first.text.to_s.sub(/_\z/, "")
                      result << text_node(before, first) unless before.empty?
                      italic = ::Ceradoc::CoreModel::ItalicElement.new(
                        children: [link],
                      )
                      result << italic
                      rest = last.text.to_s.sub(/\A_/, "")
                      result << text_node(rest, last) unless rest.empty?
                      index = last_index + 1
                      next
                    end
                  end
                end
                result << first
                index += 1
              end
              result
            end

            def next_nonempty_child(children, start)
              (start...children.length).find do |i|
                child = children[i]
                !(child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.empty?)
              end
            end

            def repair_open_span_emphasis(children)
              children.each_with_index do |child, index|
                next unless child.is_a?(::Ceradoc::CoreModel::SpanElement) ||
                  child.is_a?(::Ceradoc::CoreModel::UnderlineElement)

                content = child.content.to_s
                following_index = ((index + 1)...children.length).find do |i|
                  children[i].is_a?(::Ceradoc::CoreModel::TextContent)
                end
                next unless following_index
                following = children[following_index]
                following_text = children[following_index..]
                  .take_while do |node|
                    node.is_a?(::Ceradoc::CoreModel::TextContent)
                  end.map { |node| node.text.to_s }.join
                malformed_open =
                  (child.is_a?(::Ceradoc::CoreModel::SpanElement) ||
                   child.is_a?(::Ceradoc::CoreModel::UnderlineElement)) &&
                  content.start_with?("_") && !content.end_with?("_")
                malformed_tail = Array(child.children).any? do |node|
                  node.is_a?(::Ceradoc::CoreModel::ItalicElement)
                end && following_text.match?(/\A\s*\w+_/)
                next unless (malformed_open || malformed_tail) &&
                  following_text.include?("_")

                if Array(child.children).empty?
                  italic = ::Ceradoc::CoreModel::ItalicElement.new(
                    content: content.sub(/\A_/, ""),
                  )
                  child.children = [italic]
                  child.content =
                    ::Ceradoc::CoreModel::InlineContent.text_of([italic])
                end
                prefix = following_text.split("_", 2).first.to_s
                replacement = [child]
                unless prefix.empty?
                  replacement << text_node(prefix, following)
                end
                return children[0...index] + replacement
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
