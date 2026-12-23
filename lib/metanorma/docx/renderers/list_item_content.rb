# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Shared list-item body rendering. The item's first paragraph (or
      # bare text) becomes the numbered list paragraph; every other
      # child (further paragraphs, nested lists, formula, figure, table,
      # note, ...) is dispatched in document order as a sibling block,
      # since OOXML cannot nest blocks inside a paragraph.
      module ListItemContent
        MAX_STYLE_LEVEL = 4

        private

        # The item's label from the Presentation XML `li/fmt-name` ("1)",
        # "a)", "—" ...) as literal text and a tab. Semantic XML has no
        # label: fall back to numPr +num_id+ at +level+, if there is one.
        def append_label(item, para, num_id, level)
          label = collect_all_text(item.fmt_name).to_s
          if label.strip.empty?
            para.numbering(num_id, level) if num_id
            return
          end

          para << Uniword::Wordprocessingml::Run.new(text: label)
          para << Uniword::Wordprocessingml::Run.new(
            tab: Uniword::Wordprocessingml::Tab.new,
          )
        end

        def render_item_content(item, doc, para)
          lead = Array(item.paragraphs).first
          if lead && embedded_item_block?(lead)
            return render_split_item(item, lead, doc,
                                     para)
          end

          if lead
            @inline_renderer.render(lead, para)
          else
            render_bare_item_inline(item, para)
          end

          anchor_paragraph(item, para)
          anchor_paragraph(lead, para) if lead
          doc << para
          render_item_blocks(item, doc, lead)
        end

        def embedded_item_block?(paragraph)
          each_ordered_element(paragraph) do |type, child|
            next unless type == :element

            return true if ParagraphRenderer::BLOCK_ELEMENT_CLASSES.any? { |klass| child.is_a?(klass) }
          end
          false
        end

        def render_split_item(item, lead, doc, para)
          anchor_paragraph(item, para)
          anchor_paragraph(lead, para)
          renderer = ParagraphRenderer.new(
            resolver: @resolver, context: @context,
            inline_renderer: @inline_renderer, walker: @walker
          )
          @context.with_list do
            renderer.render_with_leading_paragraph(lead, doc, para)
          end
          render_item_blocks(item, doc, lead)
        end

        # A li with no lead paragraph carries its text inline. Its
        # fmt-name is the list label, which the list renderer supplies
        # itself (literal label or numPr), so it is never body content.
        def render_bare_item_inline(item, para)
          label = Array(item.fmt_name)
          each_ordered_element(item) do |type, obj|
            next if label.any? { |l| l.equal?(obj) }

            case type
            when :text then @inline_renderer.add_text(para, obj)
            when :element then @inline_renderer.dispatch_inline(obj, para)
            end
          end
        end

        def render_item_blocks(item, doc, lead)
          @context.with_list do
            each_ordered_element(item) do |type, obj|
              next if type == :text || obj.equal?(lead)

              @walker.dispatch(obj, doc)
            end
          end
        end

        # Zero-based nesting depth of the list being rendered.
        def list_level
          @context.list_depth
        end

        def style_level
          [list_level + 1, MAX_STYLE_LEVEL].min
        end
      end
    end
  end
end
