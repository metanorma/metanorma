# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Blocks
      # Content block for amend description and new-content elements.
      # Contains block-level content: paragraphs, notes, lists, tables, etc.
      class AmendContentBlock < Lutaml::Model::Serializable
        attribute :paragraphs,
                  Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                  collection: true
        attribute :note,
                  Metanorma::Document::Components::Blocks::NoteBlock,
                  collection: true
        attribute :admonition,
                  "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                  collection: true
        attribute :ol,
                  Metanorma::Document::Components::Lists::OrderedList,
                  collection: true
        attribute :ul,
                  Metanorma::Document::Components::Lists::UnorderedList,
                  collection: true
        attribute :dl,
                  Metanorma::Document::Components::Lists::DefinitionList,
                  collection: true
        attribute :figure,
                  "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                  collection: true
        attribute :table,
                  Metanorma::Document::Components::Tables::TableBlock,
                  collection: true
        attribute :formula,
                  Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                  collection: true
        attribute :quote,
                  Metanorma::Document::Components::MultiParagraph::QuoteBlock,
                  collection: true
        attribute :sourcecode,
                  Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                  collection: true
        attribute :example,
                  Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
                  collection: true
        # String class names: a constant here would trigger the
        # ClauseSection autoload while StandardReferencesSection's own
        # autoload is still in flight, breaking const resolution.
        attribute :clause,
                  "Metanorma::Standoc::Document::Sections::ClauseSection",
                  collection: true

        xml do
          map_element "p", to: :paragraphs
          map_element "note", to: :note
          map_element "admonition", to: :admonition
          map_element "ol", to: :ol
          map_element "ul", to: :ul
          map_element "dl", to: :dl
          map_element "figure", to: :figure
          map_element "table", to: :table
          map_element "formula", to: :formula
          map_element "quote", to: :quote
          map_element "sourcecode", to: :sourcecode
          map_element "example", to: :example
          map_element "clause", to: :clause
        end
      end
    end
  end
end
