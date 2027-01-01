# frozen_string_literal: true

module Metanorma
  module Docx
    module Renderers
      # Lists whose items carry no marker (metanorma-pdfa#103): the
      # presentation XML writes an empty fmt-name and puts the list type
      # among nobullet / no-bullet / none (legacy XML also carries the
      # +nobullet+ attribute). Their items render as plain body paragraphs
      # without numbering, as the legacy Word output did; nested lists keep
      # their own markers.
      module BulletlessList
        NO_BULLET_TYPES = %w(nobullet no-bullet none).freeze

        # Whether +list+ suppresses its item markers.
        def bulletless_list?(list)
          NO_BULLET_TYPES.include?(attribute_value(list, :type).to_s) ||
            attribute_value(list, :nobullet) == true
        end

        private

        # Render +list+'s items as plain paragraphs: no marker label is
        # appended and no numbering is requested (the +list_paragraph+
        # style carries none either, unlike the list styles).
        def render_bulletless_items(list, doc)
          style = @resolver.paragraph_style(:list_paragraph)
          Array(list.listitem).each do |item|
            para = Uniword::Builder::ParagraphBuilder.new
            para.style = style if style
            render_item_content(item, doc, para)
          end
        end
      end
    end
  end
end
