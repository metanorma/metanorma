# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Renders an UnorderedList as a sequence of dash-bullet paragraphs
      # carrying the Era C `ListContinue1..4` paragraph style by nesting
      # depth.
      #
      # `ListContinue1` itself carries numPr=numId 3 (dash bullets), so
      # the style alone produces both visual formatting AND numbering.
      # We still set the numId explicitly to be robust against templates
      # where `ListContinue1` does not carry its own numPr.
      class UnorderedListRenderer
        include Base
        include ListAttachments
        include ListItemContent

        def render(list, doc)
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
          para.numbering(num_id, 0) if num_id
          render_item_content(item, doc, para)
        end
      end
    end
  end
end
