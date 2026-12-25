# frozen_string_literal: true

module Metanorma
  module Standoc
    module Document
      module Terms
        # Presentation-layer rendering of a term definition: the
        # formatted definition block emitted alongside the semantic
        # `definition` verbal expression. Carries the block children
        # (`p`, `termnote`, `dl`, `ol`, `ul`,
        # `formula`, `table`, `figure`) so no front-matter term
        # content is lost.
        class FmtDefinition < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :p, Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                    collection: true
          attribute :termnote, Metanorma::Standoc::Document::Terms::TermNote,
                    collection: true
          attribute :dl, Metanorma::Document::Components::Lists::DefinitionList
          attribute :ol, Metanorma::Document::Components::Lists::OrderedList,
                    collection: true
          attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                    collection: true
          attribute :formula,
                    Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                    collection: true
          attribute :table, Metanorma::Document::Components::Tables::TableBlock,
                    collection: true
          attribute :figure,
                    Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
                    collection: true
          attribute :semx,
                    Metanorma::Standoc::Document::Terms::FmtDefinitionSemx,
                    collection: true

          xml do
            element "fmt-definition"
            ordered
            map_attribute "id", to: :id
            map_element "p", to: :p
            map_element "termnote", to: :termnote
            map_element "dl", to: :dl
            map_element "ol", to: :ol
            map_element "ul", to: :ul
            map_element "formula", to: :formula
            map_element "table", to: :table
            map_element "figure", to: :figure
            map_element "semx", to: :semx
          end
        end
      end
    end
  end
end
