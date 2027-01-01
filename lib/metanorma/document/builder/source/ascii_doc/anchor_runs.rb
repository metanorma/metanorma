# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      class Source
        class AsciiDoc
          # A source line carrying several block anchors (`[[a]] [[b]]`):
          # Ceradoc's AsciiDoc parser keeps only the last anchor, while the
          # legacy front end renders a bookmark for every anchor in source
          # order. Restore the dropped anchors beside the surviving one.
          class AnchorRuns
            ANCHOR = /\[\[([^\[\],]+)(?:,[^\[\]]*)?\]\]/.freeze
            ANCHOR_ONLY = /\A(?:\s*\[\[[^\[\]]+\]\])+\s*\z/.freeze
            private_constant :ANCHOR, :ANCHOR_ONLY

            def self.apply(core, texts)
              new.apply(core, texts)
              core
            end

            def apply(core, texts)
              runs(texts).each do |ids|
                restore(core, ids)
              end
            end

            private

            def runs(texts)
              texts.flat_map do |text|
                text.to_s.lines.filter_map do |line|
                  next unless ANCHOR_ONLY.match?(line)

                  ids = line.scan(ANCHOR).flatten.map(&:strip)
                  ids if ids.size > 1
                end
              end
            end

            def restore(core, ids)
              target = find_anchor(core, ids.last)
              return unless target

              parent = parent_array(core, target)
              return unless parent

              existing = ids.filter_map { |id| find_anchor(core, id) }
              index = parent.index(target)
              ids[0...-1].reverse_each do |id|
                next if existing.any? { |anchor| anchor.target.to_s == id }

                anchor = target.class.new(
                  format_type: target.format_type,
                  target: id,
                  content: target.content,
                )
                parent.insert(index, anchor)
              end
            end

            def find_anchor(core, id)
              collect_anchors(core).find { |anchor| anchor.target.to_s == id }
            end

            def collect_anchors(node, seen = {}.compare_by_identity, out = [])
              return out if node.nil? || seen[node]
              return out unless node.is_a?(Array) ||
                node.is_a?(Lutaml::Model::Serializable)

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_anchors(child, seen, out) }
                return out
              end
              if node.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                  node.resolve_format_type == "anchor"
                out << node
              end
              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                collect_anchors(value, seen, out) if
                  value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
              end
              out
            end

            def parent_array(node, target, seen = {}.compare_by_identity)
              return nil if node.nil? || seen[node]
              return nil unless node.is_a?(Array) ||
                node.is_a?(Lutaml::Model::Serializable)

              seen[node] = true
              if node.is_a?(Array)
                return node if node.any? { |child| child.equal?(target) }

                node.each do |child|
                  found = parent_array(child, target, seen)
                  return found if found
                end
                return nil
              end
              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                next unless value.is_a?(Array) ||
                  value.is_a?(Lutaml::Model::Serializable)

                found = parent_array(value, target, seen)
                return found if found
              end
              nil
            end
          end
        end
      end
    end
  end
end
