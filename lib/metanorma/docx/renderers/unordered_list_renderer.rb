# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders an UnorderedList as `ListContinue1..4` paragraphs (by
      # nesting depth) whose bullet ("—", "•", ...) is literal text
      # followed by a tab, as OrderedListRenderer writes its labels. The
      # bullet comes from the Presentation XML `li/fmt-name`; core ships
      # no numbering.xml, so a style-borne numPr would draw nothing.
      # Semantic XML (no label) falls back to the :dash_list numbering,
      # when a style mapping supplies one.
      class UnorderedListRenderer
        include Base
        include ListAttachments
        include ListItemContent
        include BulletlessList

        def render(list, doc)
          if bulletless_list?(list)
            render_bulletless_items(list, doc)
            render_attached_notes(list, doc)
            return
          end

          num_id = @resolver.numbering_id(:dash_list)
          style = @resolver.paragraph_style(:"list_continue#{style_level}")
          Array(list.listitem).each do |item|
            render_item(item, doc, num_id, style)
          end
          render_attached_notes(list, doc)
        end

        private

        def render_item(item, doc, num_id, style_id)
          para = Uniword::Builder::ParagraphBuilder.new
          para.style = style_id if style_id
          append_label(item, para, num_id, 0)
          render_item_content(item, doc, para)
        end
      end
    end
  end
end
