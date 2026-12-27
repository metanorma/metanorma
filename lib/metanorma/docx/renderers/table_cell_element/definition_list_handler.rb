# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      module TableCellElement
        # Renders a <dl> inside a table cell as one paragraph per dt and
        # dd, each carrying the cell's row-type style. Inline content,
        # footnotes included, goes through the cell's own renderers; a dd
        # that holds lists, a nested dl or a table hands each child to
        # the cell dispatcher.
        class DefinitionListHandler
          include Base
          include ModelUtils

          NESTED_BLOCKS = %w[ul ol dl table note termnote example termexample
                             sourcecode figure formula quote].freeze

          def render(element, target)
            terms = Array(element.dt)
            definitions = Array(element.dd)
            append_paragraph(nil, target) if terms.empty? && definitions.empty?
            [terms.size, definitions.size].max.times do |index|
              append_paragraph(terms[index], target) if terms[index]
              render_definition(definitions[index], target)
            end
          end

          private

          def render_definition(node, target)
            if nested_blocks?(node)
              each_ordered_element(node) do |type, child|
                if type == :text
                  append_loose_text(child, target)
                else
                  if child.is_a?(Metanorma::Standoc::Document::Terms::TermNote)
                    term_note_renderer.render(child, target)
                  else
                    dispatcher.call(child, target)
                  end
                  # A w:tc may not end in, or fuse, a w:tbl.
                  next unless table?(child)

                  target << Uniword::Builder::ParagraphBuilder.new
                end
              end
            else
              paragraphs_of(node).each { |part| append_paragraph(part, target) }
            end
          end

          def term_note_renderer
            @term_note_renderer ||= NoteRenderer.new(
              resolver: @resolver, context: @inline_renderer.context,
              inline_renderer: @inline_renderer, walker: Walker.new(dispatcher)
            )
          end

          def append_loose_text(text, target)
            return if text.strip.empty?

            para = Uniword::Builder::ParagraphBuilder.new
            para.style = target_style(target) if target.style_key
            para << text.strip
            target << para
          end

          def table?(child)
            child.is_a?(Metanorma::Document::Components::Tables::TableBlock)
          end

          def nested_blocks?(node)
            ordered?(node) &&
              node.element_order.any? do |entry|
                entry.element? && NESTED_BLOCKS.include?(entry.name)
              end
          end

          # A dd of several <p> becomes one paragraph each, not one run-on
          # paragraph. The dd model carries its paragraphs on +p+ whatever
          # class the parse minted for it (Lists::Definition in the basic
          # document model, DdElement in the ISO component model), so the
          # split keys on the attribute's presence, not on one class.
          def paragraphs_of(node)
            return [] unless node

            parts = node.class.method_defined?(:p) ? Array(node.p) : []
            only_paragraphs = Array(node.element_order).all? do |entry|
              paragraph_or_blank?(entry)
            end
            parts.size > 1 && only_paragraphs ? parts : [node]
          end

          # A nil node gives an empty paragraph: a w:tc needs one w:p.
          def append_paragraph(node, target)
            para = Uniword::Builder::ParagraphBuilder.new
            para.style = target_style(target) if target.style_key
            @inline_renderer.render(node, para) if node
            target << para
          end
        end
      end
    end
  end
end
