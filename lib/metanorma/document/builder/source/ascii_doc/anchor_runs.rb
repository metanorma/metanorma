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
            LEADING_ANCHOR_LINE =
              /\A[ \t]*((?:\[\[[^\[\]]+\]\][ \t]*)+)(\S.*)\z/.freeze
            private_constant :ANCHOR, :ANCHOR_ONLY, :LEADING_ANCHOR_LINE

            def self.apply(core, texts)
              new.apply(core, texts)
              core
            end

            # Ceradoc treats a leading inline anchor (`[[REQ_r1]]Text`)
            # as a block anchor on the paragraph and drops it from the
            # paragraph's children. Recover those anchors from the source
            # and place them at the start of their paragraph as inline
            # bookmarks, as the legacy front end renders them.
            def self.restore_leading_inline_anchors(core, texts)
              new.restore_leading_inline_anchors(core, texts)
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

            public

            def restore_leading_inline_anchors(core, texts)
              entries = leading_anchor_entries(texts)
              return if entries.empty?

              paragraphs = collect_paragraphs(core).map do |node|
                [node, paragraph_signature(node)]
              end
              cursor = 0
              entries.each do |ids, signature, line_no|
                target, cursor = find_leading_paragraph(
                  paragraphs, cursor, signature, line_no,
                )
                prepend_anchors(target, ids) if target
              end
            end

            def leading_anchor_entries(texts)
              Array(texts).flat_map do |text|
                entries = []
                fence = nil
                line_no = 0
                text.to_s.each_line do |line|
                  line_no += 1
                  stripped = line.strip
                  if fence
                    fence = nil if stripped == fence
                    next
                  end
                  if stripped.match?(/\A(?:-{4,}|\.{4,}|\+{4,}|\/{4,})\z/)
                    fence = stripped
                    next
                  end
                  next if stripped.start_with?("//")

                  match = LEADING_ANCHOR_LINE.match(line.chomp)
                  next unless match

                  ids = match[1].scan(ANCHOR).flatten.map(&:strip)
                  next if ids.empty?

                  entries << [ids, text_signature(match[2]), line_no]
                end
                entries
              end
            end

            def text_signature(text)
              text.to_s.gsub(/\A\[\[[^\]]*\]\]/, "")
                .gsub(/[^\p{Alnum}]+/, "")[0, 24].to_s.downcase
            end

            def paragraph_signature(node)
              parts = []
              collect_text(node.children, parts)
              text_signature(parts.join)
            end

            def collect_text(node, parts)
              case node
              when Array
                node.each { |child| collect_text(child, parts) }
              when ::Ceradoc::CoreModel::TextContent
                parts << node.text.to_s
              when ::Ceradoc::CoreModel::InlineElement
                nested = Array(node.children) + Array(node.nested_elements)
                if nested.empty?
                  parts << node.content.to_s
                else
                  nested.each { |child| collect_text(child, parts) }
                end
              when ::Ceradoc::CoreModel::Base
                WalkableAttributes.names(node.class).each do |name|
                  next if %i[element_order metadata_entries
                             element_attributes edges].include?(name)

                  value = node.public_send(name)
                  collect_text(value, parts) if value.is_a?(Array) ||
                    value.is_a?(::Ceradoc::CoreModel::Base)
                end
              end
            end

            def collect_paragraphs(node, seen = {}.compare_by_identity,
                                   out = [])
              return out if node.nil? || seen[node]
              return out unless node.is_a?(Array) ||
                node.is_a?(Lutaml::Model::Serializable)

              seen[node] = true
              if node.is_a?(Array)
                node.each { |child| collect_paragraphs(child, seen, out) }
                return out
              end
              out << node if node.is_a?(::Ceradoc::CoreModel::ParagraphBlock)
              WalkableAttributes.names(node.class).each do |name|
                next if %i[element_order metadata_entries element_attributes
                           edges].include?(name)

                value = node.public_send(name)
                collect_paragraphs(value, seen, out) if
                  value.is_a?(Array) ||
                    value.is_a?(Lutaml::Model::Serializable)
              end
              out
            end

            def find_leading_paragraph(paragraphs, cursor, signature, line_no)
              if !signature.empty?
                paragraphs.each_with_index do |(node, text), index|
                  next if index < cursor
                  next unless node.source_line.to_i == line_no
                  next unless text.start_with?(signature)

                  return [node, index + 1]
                end
                paragraphs.each_with_index do |(node, text), index|
                  next if index < cursor
                  next unless text.start_with?(signature) ||
                    signature.start_with?(text) && !text.empty?

                  return [node, index + 1]
                end
              end
              paragraphs.each_with_index do |(node, _text), index|
                next if index < cursor
                next unless node.source_line.to_i == line_no

                return [node, index + 1]
              end
              [nil, cursor]
            end

            def prepend_anchors(node, ids)
              children = Array(node.children)
              present = children.filter_map do |child|
                child.target.to_s if
                  child.is_a?(::Ceradoc::CoreModel::InlineElement) &&
                    child.resolve_format_type == "anchor"
              end
              missing = ids.reject { |id| present.include?(id) }
              return if missing.empty?

              if children.empty?
                content = node.content.to_s
                children = [::Ceradoc::CoreModel::TextContent.new(text: content)] unless
                  content.empty?
              end
              anchors = missing.map do |id|
                ::Ceradoc::CoreModel::InlineElement.new(
                  format_type: "anchor", target: id, content: "",
                )
              end
              node.children = anchors + children if node.respond_to?(:children=)
            end

            private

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
