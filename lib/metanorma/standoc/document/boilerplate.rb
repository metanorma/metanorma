# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    class Boilerplate < Lutaml::Model::Serializable
      attribute :copyright_statement,
                Metanorma::Standoc::Document::Sections::ContentSection,
                collection: true
      attribute :license_statement,
                Metanorma::Standoc::Document::Sections::ContentSection,
                collection: true
      attribute :legal_statement,
                Metanorma::Standoc::Document::Sections::ContentSection,
                collection: true
      attribute :feedback_statement,
                Metanorma::Standoc::Document::Sections::ContentSection,
                collection: true
      attribute :clause,
                Metanorma::Standoc::Document::Sections::ContentSection,
                collection: true
      attribute :paragraphs,
                Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                collection: true
      attribute :quote_blocks,
                Metanorma::Document::Components::MultiParagraph::QuoteBlock,
                collection: true

      xml do
        element "boilerplate"
        ordered
        map_element "copyright-statement", to: :copyright_statement
        map_element "license-statement", to: :license_statement
        map_element "legal-statement", to: :legal_statement
        map_element "feedback-statement", to: :feedback_statement
        map_element "clause", to: :clause
        map_element "p", to: :paragraphs
        map_element "quote", to: :quote_blocks
      end
    end
  end
end
