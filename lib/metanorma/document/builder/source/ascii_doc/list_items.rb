# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # A list item's anchor (`[[id]]` or `[[id,reftext]]` before the
          # item's text): the AsciiDoc CoreModel keeps the anchor as literal
          # text at the start of the item; the anchor is the item's id and
          # its text starts after the marker.
          class ListItems
            ANCHOR = /\A\s*\[\[([^,\]]+)(?:,[^\]]*)?\]\]\s*/.freeze
            private_constant :ANCHOR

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
                if node.is_a?(::Ceradoc::CoreModel::ListItem)
                  extract_anchor(node)
                end
                WalkableAttributes.names(node.class).each do |name|
                  value = node.public_send(name)
                  walk(value, seen) if
                    value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
                end
              end
            end

            def extract_anchor(item)
              children = Array(item.children)
              first_child = children.first
              if first_child.is_a?(::Ceradoc::CoreModel::ParagraphBlock) &&
                  !first_child.id.to_s.empty? && item.id.to_s.empty?
                item.id = first_child.id.to_s
                first_child.id = nil
                return
              end
              first = children.find do |child|
                !child.is_a?(::Ceradoc::CoreModel::TextContent) ||
                  !child.text.to_s.strip.empty?
              end
              return unless first.is_a?(::Ceradoc::CoreModel::TextContent)

              match = ANCHOR.match(first.text.to_s) or return
              anchor = match[1].to_s.strip
              item.id = anchor unless anchor.empty?
              stripped = first.text.to_s.sub(ANCHOR, "")
              if stripped.empty?
                item.children = children - [first]
              else
                first.text = stripped
              end
              item.content = item.content.to_s.sub(ANCHOR, "")
            end
          end
        end
      end
    end
  end
end
