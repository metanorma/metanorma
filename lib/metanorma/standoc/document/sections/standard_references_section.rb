# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      # The `StandardReferencesSection` class within _StandardDocument_
      # is used to represent a bibliography section.
      # It is used to collate references within the document, where
      # there could be one or more of such sections within a document.
      #
      # For example, some standardization documents differentiate
      # normative or informative references, some split references into
      # sections organized by concept relevance.
      #
      # Similar to the `ReferencesSection` of the _BasicDocument_ model,
      # they are leaf nodes which contain zero or more
      # bibliographical references (as modelled in Relaton), along with
      # any prefatory text.
      class StandardReferencesSection < Metanorma::Standoc::Document::Sections::StandardSection
        attribute :normative, :boolean
        attribute :obligation, :string
        attribute :hidden, :boolean
        attribute :references, Metanorma::Document::Components::BibData::BibliographicItem,
                  collection: true
        attribute :passthrough, Metanorma::Standoc::Document::Blocks::Passthrough,
                  collection: true
        attribute :note,
                  Metanorma::Document::Components::Paragraphs::ParagraphBlock, collection: true
        # Admonition children (e.g. an `[EDITOR]` editorial note placed
        # after the reference list) are part of the section content:
        # without the mapping they were dropped at model ingest and never
        # reached the renderers (metanorma-iso#1764).
        attribute :admonition,
                  Metanorma::Document::Components::MultiParagraph::AdmonitionBlock,
                  collection: true
        attribute :p,
                  Metanorma::Document::Components::Paragraphs::ParagraphBlock, collection: true
        # An amendment quotes the reference entries it changes or adds.
        attribute :quote,
                  Metanorma::Document::Components::MultiParagraph::QuoteBlock, collection: true
        attribute :table,
                  Metanorma::Document::Components::Tables::TableBlock, collection: true
        attribute :ol,
                  Metanorma::Document::Components::Lists::OrderedList, collection: true
        attribute :ul,
                  Metanorma::Document::Components::Lists::UnorderedList, collection: true

        attribute :sourcecode_blocks,
                  Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                  collection: true
        attribute :subsections,
                  "Metanorma::Standoc::Document::Sections::StandardReferencesSection",
                  collection: true
        attribute :clauses,
                  "Metanorma::Standoc::Document::Sections::ClauseSection",
                  collection: true

        # Presentation-specific attributes

        attribute :semx_id, :string
        attribute :original_id, :string
        attribute :autonum, :string
        attribute :displayorder, :integer
        attribute :title, Metanorma::Document::Components::Inline::TitleWithAnnotationElement
        attribute :fmt_title, Metanorma::Document::Components::Inline::FmtTitleElement
        attribute :fmt_xref_label,
                  Metanorma::Document::Components::Inline::FmtXrefLabelElement, collection: true
        attribute :fmt_annotation_start,
                  Metanorma::Document::Components::Inline::FmtAnnotationStartElement,
                  collection: true
        attribute :fmt_annotation_end,
                  Metanorma::Document::Components::Inline::FmtAnnotationEndElement,
                  collection: true
        attribute :subsections,
                  "Metanorma::Standoc::Document::Sections::StandardReferencesSection",
                  collection: true
        attribute :clauses,
                  "Metanorma::Standoc::Document::Sections::ClauseSection",
                  collection: true

        # Ordered: quoted entries sit between the sentences that introduce them.
        xml do # rubocop:disable Metrics/BlockLength
          element "references"
          ordered
          map_attribute "normative", to: :normative
          map_attribute "obligation", to: :obligation
          map_attribute "hidden", to: :hidden
          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
          map_attribute "autonum", to: :autonum
          map_attribute "displayorder", to: :displayorder
          map_element "title", to: :title
          map_element "p", to: :p
          map_element "quote", to: :quote
          map_element "sourcecode", to: :sourcecode_blocks
          map_element "note", to: :note
          map_element "admonition", to: :admonition
          map_element "bibitem", to: :references
          map_element "passthrough", to: :passthrough
          map_element "table", to: :table
          map_element "ol", to: :ol
          map_element "ul", to: :ul
          map_element "references", to: :subsections
          map_element "clause", to: :clauses
          map_element "fmt-title", to: :fmt_title
          map_element "fmt-xref-label", to: :fmt_xref_label
          map_element "fmt-annotation-start", to: :fmt_annotation_start
          map_element "fmt-annotation-end", to: :fmt_annotation_end
        end
      end
    end
  end
end
