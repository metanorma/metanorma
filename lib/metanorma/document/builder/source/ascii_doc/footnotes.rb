# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # Named footnotes: `footnote:name[text]` defines the content and
          # `footnote:name[]` repeats it. The CoreModel leaves a long
          # definition (or a reuse of one) as literal text or an empty
          # footnote, so recover the definition from the text run and fill
          # the reuse from it. Plain `footnote:[...]` definitions the
          # parser left as literal text are recovered too.
          class Footnotes
            MACRO = /footnote:(?:([^\s\[]+)\[([^\]]*)\]|\[([^\]]*)\])/.freeze
            private_constant :MACRO

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              @definitions = {}
              collect_definitions(core)
              walk(core)
            end

            private

            def collect_definitions(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_definitions(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                remember_definition(node) if
                  node.is_a?(::Ceradoc::CoreModel::FootnoteElement)
                if node.is_a?(::Ceradoc::CoreModel::TextContent)
                  collect_literal_definitions(node)
                end
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  collect_definitions(value, seen) if
                    value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                end
              end
            end

            def remember_definition(node)
              target = node.target.to_s
              return if target.empty?
              return if node.content.to_s.empty? &&
                Array(node.children).empty?

              @definitions[target] ||= node
            end

            def collect_literal_definitions(node)
              text = node.text.to_s
              return unless text.include?("footnote:")

              text.scan(MACRO) do
                match = Regexp.last_match
                target = match[1]
                content = target ? match[2] : match[3]
                next if target.nil? || content.empty?

                @definitions[target] ||=
                  ::Ceradoc::CoreModel::FootnoteElement.new(
                    target: target, content: content,
                    source_line: node.source_line,
                  )
              end
            end

            def walk(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                fill_reuse(node)
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  if value.is_a?(Array) && inline_children?(value)
                    expanded = expand_array(value)
                    if expanded
                      node.public_send(:"#{name}=", expanded)
                      value = node.public_send(name)
                    end
                    walk(value, seen)
                  elsif value.is_a?(Array) ||
                      value.is_a?(Lutaml::Model::Serializable)
                    walk(value, seen)
                  end
                end
              end
            end

            def fill_reuse(node)
              return unless node.is_a?(::Ceradoc::CoreModel::FootnoteElement)
              children = Array(node.children)
              raw_text = children.empty? || children.all? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent)
              end
              if raw_text && !node.content.to_s.empty?
                parsed = parse_footnote_children(node.content.to_s, node)
                unless parsed.empty?
                  node.children = parsed
                  return
                end
              end
              return unless children.empty? &&
                node.content.to_s.empty?

              definition = @definitions[node.target.to_s]
              return if definition.nil? || definition.equal?(node)

              node.content = definition.content unless
                definition.content.to_s.empty?
              node.children = Array(definition.children).dup unless
                Array(definition.children).empty?
            end

            def inline_children?(value)
              value.any? do |child|
                child.is_a?(::Ceradoc::CoreModel::TextContent) &&
                  child.text.to_s.include?("footnote:")
              end
            end

            def expand_array(children)
              collapsed = collapse_cross_footnotes(children)
              changed = !collapsed.nil?
              source = collapsed || children
              result = source.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  expanded = expand_text(child)
                  changed ||= !expanded.nil?
                  expanded || [child]
                else
                  [child]
                end
              end
              changed ? result : nil
            end

            # A footnote macro whose text span carries inline markup
            # (`footnote:[... _profile_ ...]`) arrives split across several
            # children with the opening `footnote:[` in one text run and
            # the closing `]` in a later one.
            def collapse_cross_footnotes(children)
              result = []
              changed = false
              index = 0
              while index < children.length
                child = children[index]
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  text = child.text.to_s
                  open_at = text.index("footnote:[")
                  if open_at && !text.index("]", open_at)
                    folded, next_index = fold_cross_footnote(
                      children, index, child, text, open_at
                    )
                    if folded
                      result.concat(folded)
                      index = next_index
                      changed = true
                      next
                    end
                  end
                end
                result << child
                index += 1
              end
              changed ? result : nil
            end

            def fold_cross_footnote(children, index, child, text, open_at)
              inner = []
              rest = text[(open_at + "footnote:[".length)..].to_s
              inner << ::Ceradoc::CoreModel::TextContent.new(
                text: rest, source_line: child.source_line,
              ) unless rest.empty?
              cursor = index + 1
              closing = nil
              after = nil
              while cursor < children.length
                node = children[cursor]
                if node.is_a?(::Ceradoc::CoreModel::TextContent) &&
                    node.text.to_s.include?("]")
                  parts = node.text.to_s.split("]", 2)
                  inner << ::Ceradoc::CoreModel::TextContent.new(
                    text: parts[0], source_line: node.source_line,
                  ) unless parts[0].empty?
                  after = parts[1].to_s
                  closing = node
                  cursor += 1
                  break
                end
                inner << node
                cursor += 1
              end
              return [nil, index] unless closing

              result = []
              before = text[0...open_at].to_s
              result << text_node(before, child) unless before.empty?
              content = inner.map do |node|
                if node.is_a?(::Ceradoc::CoreModel::TextContent)
                  node.text.to_s
                elsif node.is_a?(::Ceradoc::CoreModel::InlineElement)
                  node.content.to_s
                else
                  ""
                end
              end.join
              result << ::Ceradoc::CoreModel::FootnoteElement.new(
                content: content,
                children: inner,
                source_line: child.source_line,
              )
              result << text_node(after, closing) unless after.empty?
              [result, cursor]
            end

            def expand_text(node)
              text = node.text.to_s
              return unless text.include?("footnote:")

              out = []
              pos = 0
              changed = false
              text.scan(MACRO) do
                match = Regexp.last_match
                target = match[1]
                content = target ? match[2] : match[3]
                next if content.empty? && (target.nil? ||
                  !@definitions[target])

                changed = true
                if match.begin(0) > pos
                  out << text_node(text[pos...match.begin(0)], node)
                end
                out << if content.empty?
                         reuse_node(@definitions[target])
                       else
                         footnote_node(target, content, node)
                       end
                pos = match.end(0)
              end
              return unless changed

              out << text_node(text[pos..], node) if pos < text.length
              out
            end

            def footnote_node(target, content, source)
              node = ::Ceradoc::CoreModel::FootnoteElement.new(
                target: target, content: content,
                source_line: source.source_line,
              )
              children = parse_footnote_children(content, source)
              node.children = children unless children.empty?
              node
            end

            # An AsciiDoc admonition keyword at the start of a footnote body
            # is literal text in the footnote, not an admonition block.
            NOTE_PREFIX = /\A(?:NOTE|TIP|WARNING|CAUTION|IMPORTANT):[ \t]+/.freeze
            private_constant :NOTE_PREFIX

            def parse_footnote_children(content, source)
              return [] if content.to_s.empty? || @parsing_footnote
              return [] if content.to_s.match?(/footnote:[^\s\[]*\[/)

              text = content.to_s
              prefix = nil
              if (match = NOTE_PREFIX.match(text))
                prefix = match[0]
                text = text[match.end(0)..].to_s
              end

              @parsing_footnote = true
              core = ::Metanorma::Document::Builder::Source.parse(
                text, format: :asciidoc,
                literal_note_recovery: false,
              )
              result = []
              Array(core.children).each do |block|
                next if block.is_a?(::Ceradoc::CoreModel::CommentBlock) ||
                  block.is_a?(::Ceradoc::CoreModel::CommentLine)

                result << ::Ceradoc::CoreModel::TextContent.new(
                  text: " ",
                ) unless result.empty?
                if block.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
                  result.concat(Array(block.children))
                else
                  result << block
                end
              end
              result = flatten_spaced_emphasis(result)
              unless prefix.nil?
                prefix_node = ::Ceradoc::CoreModel::TextContent.new(
                  text: prefix,
                )
                if prefix_node.respond_to?(:source_line=) && source
                  prefix_node.source_line = source.source_line
                end
                result.unshift(prefix_node)
              end
              result
            ensure
              @parsing_footnote = false
            end

            EMPHASIS_MARKERS = [
              [::Ceradoc::CoreModel::BoldElement, "*"],
              [::Ceradoc::CoreModel::ItalicElement, "_"],
            ].freeze
            private_constant :EMPHASIS_MARKERS

            # Ceradoc reads `* text *` (a space inside the asterisks) as bold
            # emphasis, while AsciiDoc's constrained emphasis does not allow
            # spaces inside the markers: the stars are literal text. Restore
            # the text so the footnote matches the legacy inline parse.
            def flatten_spaced_emphasis(nodes)
              nodes.flat_map do |node|
                marker = EMPHASIS_MARKERS.find do |klass, _|
                  node.is_a?(klass)
                end&.last
                if marker && Array(node.children).empty? &&
                    node.content.to_s.match?(/\A\s|\s\z/)
                  [::Ceradoc::CoreModel::TextContent.new(
                    text: "#{marker}#{node.content}#{marker}",
                  )]
                else
                  [node]
                end
              end
            end

            def reuse_node(definition)
              node = ::Ceradoc::CoreModel::FootnoteElement.new(
                target: definition.target,
                content: definition.content,
                source_line: definition.source_line,
              )
              unless Array(definition.children).empty?
                node.children = Array(definition.children).dup
              else
                children = parse_footnote_children(definition.content,
                                                   definition)
                node.children = children unless children.empty?
              end
              node
            end

            def text_node(text, source)
              node = ::Ceradoc::CoreModel::TextContent.new(text: text)
              node.source_line = source.source_line
              node
            end
          end
        end
      end
    end
  end
end
