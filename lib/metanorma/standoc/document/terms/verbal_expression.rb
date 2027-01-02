# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Terms
      # Verbal expression of the term.
      class VerbalExpression < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :paragraph,
                  Metanorma::Document::Components::Paragraphs::ParagraphBlock, collection: true
        attribute :ol, Metanorma::Document::Components::Lists::OrderedList,
                  collection: true
        attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                  collection: true
        attribute :dl, Metanorma::Document::Components::Lists::DefinitionList,
                  collection: true
        attribute :formula,
                  Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                  collection: true
        attribute :table,
                  Metanorma::Document::Components::Tables::TableBlock,
                  collection: true
        # Legacy verbal-definition carries the term source inside the
        # verbal-definition itself, after its defining blocks.
        attribute :source, Metanorma::Standoc::Document::Terms::TermSource,
                  collection: true

        # Presentation-specific attributes

        attribute :semx_id, :string
        attribute :original_id, :string

        xml do
          element "verbal-definition"
          ordered
          map_element "p", to: :paragraph
          map_element "ol", to: :ol
          map_element "ul", to: :ul
          map_element "dl", to: :dl
          map_element "formula", to: :formula
          map_element "table", to: :table
          map_element "source", to: :source

          map_attribute "id", to: :id
          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
        end
      end
    end
  end
end
