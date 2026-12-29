# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # A named footnote reuse `footnote:name[]` (empty brackets)
          # repeats the content of the earlier `footnote:name[text]`
          # definition; the AsciiDoc CoreModel leaves the reuse as literal
          # text. Each reuse becomes a footnote element with the
          # definition's content.
          class Footnotes
            REUSE = /footnote:([^\s\[]+)\[\]/.freeze
            private_constant :REUSE

            def self.apply(core)
              new.apply(core)
              core
            end

            def apply(core)
              @definitions = {}
              collect_definitions(core)
              walk(core) unless @definitions.empty?
            end

            private

            def collect_definitions(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_definitions(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
                if node.is_a?(::Ceradoc::CoreModel::FootnoteElement) &&
                    !node.target.to_s.empty?
                  @definitions[node.target.to_s] ||= node
                end
                node.class.attributes.each_key do |name|
                  value = node.public_send(name)
                  collect_definitions(value, seen) if
                    value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                end
              end
            end

            def walk(node, seen = {}.compare_by_identity)
              return if node.nil? || seen[node]

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| walk(child, seen) }
              elsif node.is_a?(Lutaml::Model::Serializable)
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
              text.scan(REUSE) do
                match = Regexp.last_match
                name = match[1]
                definition = @definitions[name]
                next unless definition

                changed = true
                if match.begin(0) > pos
                  out << text_node(text[pos...match.begin(0)], node)
                end
                out << reuse_node(definition)
                pos = match.end(0)
              end
              return unless changed

              out << text_node(text[pos..], node) if pos < text.length
              out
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
