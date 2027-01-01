# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # The Metanorma `{{term}}` concept macro: the legacy front end
          # parses it as a term reference; the AsciiDoc CoreModel leaves
          # the braces as literal text.
          class TermMacros
            MACRO = /(?<!\{)\{\{(?!\{)(.*?[^\\])\}\}(?!\})/m.freeze
            private_constant :MACRO

            SKIP_NODES = [
              ::Ceradoc::CoreModel::TableCell,
              ::Ceradoc::CoreModel::MonospaceElement,
              ::Ceradoc::CoreModel::StemElement,
              ::Ceradoc::CoreModel::RawInlineElement,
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
                  updated = split_children(value)
                  node.public_send(:"#{name}=", updated) unless updated == value
                  walk(updated, skip, seen)
                elsif value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
                  walk(value, skip, seen)
                end
              end
            end

            def split_children(children)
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
              return [node] unless text.include?("{{")

              result = []
              position = 0
              while (match = MACRO.match(text, position))
                before = text[position...match.begin(0)]
                result << text_node(before, node) unless before.empty?
                result << ::Ceradoc::CoreModel::TermElement.new(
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
