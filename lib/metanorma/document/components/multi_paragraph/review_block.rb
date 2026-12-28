# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module MultiParagraph
        # Block intended to capture reviewer comments about some text in the document.
        class ReviewBlock < ParagraphsBlock
          attribute :table, "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true

          # The party who has offered the comment.
          attribute :reviewer, :string

          # The date when the comment was made.
          attribute :date, :string

          # Identifier for the start of the text or point in the text to which the comment applies.
          # If not provided, the comment applies in the vicinity of the place it has been inserted into the
          # text.
          attribute :applies_from, :string

          # Identifier for the end of the text to which the comment applies.
          attribute :applies_to, :string

          attribute :display_style, :string

          xml do
            element "review"
            ordered
            map_attribute "id", to: :id
            map_element "table", to: :table
            map_element "figure", to: :figure
            map_attribute "reviewer", to: :reviewer
            map_attribute "date", to: :date
            map_attribute "from", to: :applies_from
            map_attribute "to", to: :applies_to
            map_attribute "display", to: :display_style
          end
        end
      end
    end
  end
end
