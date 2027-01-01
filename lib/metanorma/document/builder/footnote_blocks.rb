# frozen_string_literal: true

module Metanorma
  module Document
    class Builder
      # The `footnoteblock:[anchor]` inline macro. The legacy front end
      # turns the macro into an <fn> carrying the content of the block
      # anchored `anchor` and removes that source block from the document;
      # the AsciiDoc CoreModel leaves the macro as literal text, so the
      # builder resolves it against the document's anchored blocks here.
      module FootnoteBlocks
        FOOTNOTE_BLOCK_MACRO = /footnoteblock:\[([^\]]*)\]/.freeze

        private

        # Index the anchored CoreModel blocks a footnoteblock macro can
        # resolve, remove the blocks it references from the document, and
        # start an empty used-target record.
        def prepare_footnote_blocks(document)
          @footnote_block_targets = {}
          @footnote_block_used = {}
          index_footnote_block_targets(document, {}.compare_by_identity)
          referenced = {}
          walk_footnote_block_nodes(document) do |node|
            next unless node.is_a?(CORE::TextContent)

            node.text.to_s.scan(FOOTNOTE_BLOCK_MACRO) do |match|
              id = match[0].to_s.strip
              referenced[id] = true unless id.empty?
            end
          end
          return if referenced.empty?

          pruned = {}.compare_by_identity
          referenced.each_key do |id|
            target = @footnote_block_targets[id]
            pruned[target] = true if target
          end
          prune_footnote_block_targets(document, pruned)
        end

        # An anchor before a single-line NOTE: is attached by Ceradoc to
        # the paragraph inside the annotation, while the legacy front end
        # anchors the note element itself; the anchored note is the
        # footnoteblock target.
        def index_footnote_block_targets(node, seen)
          return if node.nil? || seen[node]

          seen[node] = true
          if node.is_a?(Array)
            node.each { |child| index_footnote_block_targets(child, seen) }
            return
          end
          return unless node.is_a?(Lutaml::Model::Serializable)

          id = core_node_id(node)
          @footnote_block_targets[id] ||= node unless id.empty?
          WalkableAttributes.names(node.class).each do |name|
            next if %i[element_order metadata_entries element_attributes
                       edges].include?(name)

            value = node.public_send(name)
            if node.is_a?(CORE::AnnotationBlock) && name == :children
              Array(value).each do |child|
                child_id = core_node_id(child)
                next if child_id.empty?

                @footnote_block_targets[child_id] ||= node
              end
            end
            if value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
              index_footnote_block_targets(value, seen)
            end
          end
        end

        def core_node_id(node)
          node.respond_to?(:id) ? node.id.to_s : ""
        end

        def walk_footnote_block_nodes(node, seen = {}.compare_by_identity,
                                      &block)
          return if node.nil? || seen[node]

          seen[node] = true
          if node.is_a?(Array)
            node.each { |child| walk_footnote_block_nodes(child, seen, &block) }
            return
          end
          return unless node.is_a?(Lutaml::Model::Serializable)

          yield node
          WalkableAttributes.names(node.class).each do |name|
            next if %i[element_order metadata_entries element_attributes
                       edges].include?(name)

            value = node.public_send(name)
            if value.is_a?(Array) || value.is_a?(Lutaml::Model::Serializable)
              walk_footnote_block_nodes(value, seen, &block)
            end
          end
        end

        # Remove the referenced anchored blocks so they survive only as
        # the resolved footnote's content.
        def prune_footnote_block_targets(node, ids, seen = {}.compare_by_identity)
          return node if node.nil? || seen[node]

          seen[node] = true
          if node.is_a?(Array)
            kept = node.reject { |child| footnote_block_target?(child, ids) }
            kept.each { |child| prune_footnote_block_targets(child, ids, seen) }
            return kept
          end
          return node unless node.is_a?(Lutaml::Model::Serializable)

          WalkableAttributes.names(node.class).each do |name|
            next if %i[element_order metadata_entries element_attributes
                       edges].include?(name)

            value = node.public_send(name)
            next unless value.is_a?(Array) ||
              value.is_a?(Lutaml::Model::Serializable)

            updated = prune_footnote_block_targets(value, ids, seen)
            node.public_send(:"#{name}=", updated) unless updated.equal?(value)
          end
          node
        end

        def footnote_block_target?(node, pruned)
          node.is_a?(CORE::Base) && pruned[node] ? true : false
        end

        # The <fn> a `footnoteblock:[anchor]` macro resolves to: an empty
        # footnote carrying the target block's content, or the legacy
        # unresolved-macro error.
        def footnote_block_fn(anchor)
          anchor = anchor.to_s.strip
          fn = C::Inline::FnElement.new(id: "_#{Metanorma::Utils.random_uuid}")
          target = @footnote_block_targets[anchor]
          if target
            @footnote_block_used[anchor] = true
            footnote_block_content(fn, target, "footnote-block/#{anchor}")
          else
            @converter&.log&.add("STANDOC_15", nil, params: [anchor])
            append(fn, "p",
                   paragraph(CORE::ParagraphBlock.new(content: "[ERROR]"),
                             "footnote-block/#{anchor}/p", authored: false))
          end
          fn.reference = footnote_reference(fn)
          fn
        end

        def footnote_block_content(fn, target, path)
          if target.is_a?(CORE::AnnotationBlock) ||
              target.is_a?(CORE::ParagraphBlock)
            inlines, blocks = Array(target.children).partition do |child|
              inline_child?(child)
            end
            if inlines.empty? && blocks.empty?
              append(fn, "p",
                     paragraph(target, "#{path}/p", authored: false))
            else
              unless inlines.empty?
                append(fn, "p",
                       paragraph(target, "#{path}/p", authored: false,
                                                     children: inlines))
              end
              blocks.each_with_index do |child, i|
                block(fn, child, "#{path}/#{i}")
              end
            end
          else
            block(fn, target, path)
          end
        end
      end
    end
  end
end
