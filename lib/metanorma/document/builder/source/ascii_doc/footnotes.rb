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
                node.class.attributes.each_key do |name|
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
                node.class.attributes.each_key do |name|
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
              return unless Array(node.children).empty? &&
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
              changed = false
              result = children.flat_map do |child|
                if child.is_a?(::Ceradoc::CoreModel::TextContent)
                  expanded = expand_text(child)
                  changed ||= expanded
                  expanded || [child]
                else
                  [child]
                end
              end
              changed ? result : nil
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
              node
            end

            def reuse_node(definition)
              node = ::Ceradoc::CoreModel::FootnoteElement.new(
                target: definition.target,
                content: definition.content,
                source_line: definition.source_line,
              )
              unless Array(definition.children).empty?
                node.children = Array(definition.children).dup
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
