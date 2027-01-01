# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The Metanorma `span:role[text]` inline macro: the AsciiDoc
          # CoreModel leaves the macro as literal text in its text runs
          # (and in the `content` string of an inline element whose text
          # nests one, e.g. emphasis, a footnote, an xref display text or
          # a role-quoted span). The macro wraps its content, inline
          # substituted like any other text, in a span whose class is the
          # macro target; the content ends at the first unescaped closing
          # bracket (the AsciiDoctor macro delimiter, not a balanced
          # bracket pair). The equivalent role-quoted `[.role]#text#`
          # form is already a CoreModel SpanElement.
          class Spans
            # `span:(\S+?)[...]` — the macro target, up to the opening
            # bracket, holds no whitespace.
            MACRO_OPEN = /span:(\S+?)\[/.freeze
            private_constant :MACRO_OPEN

            # Inline elements whose content is not text to substitute:
            # stem math, raw passthrough, term designations (whose content
            # the builder splits as a term reference) and line breaks.
            CONTENT_EXEMPT = [
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
              ::Ceradoc::CoreModel::TermElement,
              ::Ceradoc::CoreModel::LineBreakElement,
              ::Ceradoc::CoreModel::HardLineBreakElement,
            ].freeze
            private_constant :CONTENT_EXEMPT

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
              elsif node.is_a?(Lutaml::Model::Serializable)
                return if node.is_a?(::Ceradoc::CoreModel::TableCell)

                walk_attributes(node, seen)
                expand_content(node)
              end
            end

            def walk_attributes(node, seen)
              WalkableAttributes.names(node.class).each do |name|
                value = node.public_send(name)
                next unless value.is_a?(Array) ||
                  value.is_a?(Lutaml::Model::Serializable)

                if mixed_inline?(value)
                  value = expand_attribute(node, name, value) if span_text?(value)
                  walk(value, seen)
                else
                  walk(value, seen)
                end
              end
            end

            def expand_attribute(node, name, value)
              expanded, = parse_nodes(value)
              node.public_send(:"#{name}=", expanded)
              node.public_send(name)
            end

            # An element's text is its `content` string when the CoreModel
            # found no nested inline element to build children from: a
            # span macro left literal there is expanded into children.
            def expand_content(node)
              return unless node.is_a?(::Ceradoc::CoreModel::InlineElement)
              return if CONTENT_EXEMPT.any? { |klass| node.is_a?(klass) }
              return if node.resolve_format_type == "attribute_reference"
              return unless Array(node.children).empty?
              return unless Array(node.nested_elements).empty?

              content = node.content.to_s
              return unless content.include?("span:")

              expanded, changed = parse_text(content, node)
              return unless changed

              node.children = expanded
              node.content = ::Ceradoc::CoreModel::InlineContent.text_of(expanded)
            end

            def mixed_inline?(value)
              value.is_a?(Array) && value.any? do |item|
                inline_node?(item)
              end
            end

            def span_text?(value)
              value.any? do |item|
                item.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  item.text.to_s.include?("span:")
              end
            end

            def inline_node?(node)
              node.is_a?(::Ceradoc::CoreModel::TextContent) ||
                node.is_a?(::Ceradoc::CoreModel::InlineElement)
            end

            # Parse the span macros of a text run; returns the replacement
            # nodes and whether any macro expanded.
            def parse_text(text, source)
              parse_segments([[:text, text, source]])
            end

            def parse_nodes(nodes)
              segments = nodes.map do |node|
                if node.is_a?(::Ceradoc::CoreModel::TextContent)
                  [:text, node.text.to_s, node]
                elsif inline_node?(node) ||
                    node.is_a?(::Ceradoc::CoreModel::Image)
                  [:atom, node]
                else
                  [:barrier, node]
                end
              end
              parse_segments(segments)
            end

            def parse_segments(segments)
              cursor = { si: 0, off: 0 }
              out = []
              changed = parse(segments, cursor, out)
              [out, changed]
            end

            def parse(segments, cursor, out)
              changed = false
              settle(segments, cursor)
              while cursor[:si] < segments.length
                kind, payload, source = segments[cursor[:si]]
                unless kind == :text
                  out << payload
                  cursor[:si] += 1
                  cursor[:off] = 0
                  settle(segments, cursor)
                  next
                end

                match = MACRO_OPEN.match(payload, cursor[:off])
                if match.nil?
                  emit_text(out, payload[cursor[:off]..], source)
                  cursor[:si] += 1
                  cursor[:off] = 0
                  settle(segments, cursor)
                  next
                end
                if escaped?(payload, match, cursor[:off])
                  emit_text(out, payload[cursor[:off]...(match.begin(0) - 1)],
                            source)
                  emit_text(out, payload[match.begin(0)...match.end(0)], source)
                  cursor[:off] = match.end(0)
                  next
                end

                emit_text(out, payload[cursor[:off]...match.begin(0)], source)
                saved = [cursor[:si], cursor[:off]]
                cursor[:off] = match.end(0)
                content = parse_until_close(segments, cursor)
                if content.nil?
                  cursor[:si], cursor[:off] = saved
                  cursor[:off] = match.end(0)
                  emit_text(out, match[0], source)
                  next
                end

                children, = parse_nodes(content)
                out << span_node(match[1], children, source)
                changed = true
                settle(segments, cursor)
              end
              changed
            end

            # The nodes of a macro body: text runs up to the first
            # unescaped closing bracket, and the inline elements between
            # them. A block node or the end of the sequence without a
            # closing bracket means the macro does not close.
            def parse_until_close(segments, cursor)
              content = []
              saved = [cursor[:si], cursor[:off]]
              while cursor[:si] < segments.length
                kind, payload, source = segments[cursor[:si]]
                if kind == :text
                  close = close_bracket(payload, cursor[:off])
                  if close
                    emit_text(content, payload[cursor[:off]...close], source)
                    cursor[:off] = close + 1
                    return content
                  end

                  emit_text(content, payload[cursor[:off]..], source)
                  cursor[:si] += 1
                  cursor[:off] = 0
                elsif kind == :atom
                  content << payload
                  cursor[:si] += 1
                  cursor[:off] = 0
                else
                  break
                end
              end
              cursor[:si], cursor[:off] = saved
              nil
            end

            def settle(segments, cursor)
              while cursor[:si] < segments.length
                kind, payload = segments[cursor[:si]]
                return unless kind == :text
                return if cursor[:off] < payload.length

                cursor[:si] += 1
                cursor[:off] = 0
              end
            end

            def close_bracket(text, from)
              index = from
              while (close = text.index("]", index))
                return close unless close.positive? && text[close - 1] == "\\"

                index = close + 1
              end
              nil
            end

            def escaped?(payload, match, from)
              match.begin(0) > from && payload[match.begin(0) - 1] == "\\"
            end

            def emit_text(out, text, source)
              return if text.nil? || text.empty?

              node = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.source_line = source.source_line
              out << node
            end

            def span_node(target, children, source)
              span = ::Ceradoc::CoreModel::SpanElement.new(
                element_attributes: [
                  ::Ceradoc::CoreModel::ElementAttribute.new(
                    name: "class", value: target
                  ),
                ],
                children: children,
                content: ::Ceradoc::CoreModel::InlineContent.text_of(children),
                source_line: source.source_line,
              )
              span
            end
          end
        end
      end
    end
  end
end
