# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module MultiParagraph
        class QuoteBlock < ParagraphsBlock
          attribute :source, Metanorma::Document::Components::ReferenceElements::ReferenceToCitationElement
          attribute :author, QuoteAuthorElement
          attribute :paragraphs,
                    Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                    collection: true
          attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                    collection: true
          attribute :ol, Metanorma::Document::Components::Lists::OrderedList,
                    collection: true
          attribute :table, Metanorma::Document::Components::Tables::TableBlock,
                    collection: true
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          attribute :note, Metanorma::Document::Components::Blocks::NoteBlock,
                    collection: true
          attribute :admonition,
                    "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                    collection: true
          attribute :dl, Metanorma::Document::Components::Lists::DefinitionList,
                    collection: true
          attribute :formula,
                    Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                    collection: true
          attribute :sourcecode,
                    "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true
          attribute :bookmark, Metanorma::Document::Components::IdElements::Bookmark,
                    collection: true
          attribute :attribution, "Metanorma::Document::Components::Inline::AttributionElement"
          attribute :json_type, :string

          def json_type
            "quote"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "source", to: :source
            map "author", to: :author
          end

          xml do
            element "quote"
            ordered
            map_attribute "id", to: :id
            map_element "source", to: :source
            map_element "author", to: :author
            map_element "p", to: :paragraphs
            map_element "ul", to: :ul
            map_element "ol", to: :ol
            map_element "table", to: :table
            map_element "figure", to: :figure
            map_element "note", to: :note
            map_element "admonition", to: :admonition
            map_element "dl", to: :dl
            map_element "formula", to: :formula
            map_element "sourcecode", to: :sourcecode
            map_element "bookmark", to: :bookmark
            map_element "attribution", to: :attribution
          end
        end
      end
    end
  end
end
