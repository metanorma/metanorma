# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module MultiParagraph
        # A sidebar block outside of the main flow of text,
        # conveying particular warnings or supplementary text to the reader.
        class AdmonitionBlock < ParagraphsBlock
          # Subclass of admonition determining how it is to be rendered; e.g.
          # Warning, Note, Tip.
          # Distinct admonition types are often associated with distinct icons or rendering.
          # Values are the union of AdmonitionType across current flavor grammars:
          #   basicdoc + isodoc: caution, editorial, important, note, statement,
          #     tip, warning, box
          #   isostandard.rng / un.rng: danger, safety precautions
          #   bsi.rng / jis.rng: commentary
          attribute :anchor, :string
          attribute :type, :string,
                    values: %w[danger caution warning important
                               safety\ precautions editorial tip note
                               commentary statement box]

          # Caption of admonition.
          attribute :name, Metanorma::Document::Components::TextElements::TextElement,
                    collection: true

          # Subclass of admonition allowing different runs of admonitions to be labelled
          # and auto-numbered differently, even if they are of the same type.
          # Typically is a subclass of an admonition type.
          attribute :block_class, :string

          # Location where the content of the admonition is accessible as an external document.
          attribute :uri, :string

          # Target cross-reference for the admonition (BSI).
          attribute :target, :string

          # Whether the admonition is excluded from automatic numbering (UN).
          attribute :unnumbered, :boolean

          # Paragraphs within the admonition.
          attribute :ul,
                    "Metanorma::Document::Components::Lists::UnorderedList",
                    collection: true

          attribute :ol,
                    "Metanorma::Document::Components::Lists::OrderedList",
                    collection: true

          attribute :dl,
                    "Metanorma::Document::Components::Lists::DefinitionList"

          # Quotations, such as an epigraph set inside a tip.
          attribute :quote,
                    "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
                    collection: true

          attribute :paragraphs,
                    Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                    collection: true

          # A figure set inside the admonition (a boxed example with its picture).
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true

          # Display blocks the admonition carries: a display formula, a
          # source listing, an example or a table.
          attribute :formula,
                    "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true

          attribute :sourcecode,
                    "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true

          attribute :example,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true

          attribute :table,
                    "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true

          attribute :passthrough,
                    "Metanorma::Document::Components::Blocks::Passthrough",
                    collection: true

          # Presentation-specific elements
          attribute :fmt_name, Metanorma::Document::Components::Inline::FmtNameElement

          attribute :json_type, :string

          def json_type
            "admonition"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "name", to: :name
            map "admonition_type", to: :type
          end

          attribute :coverpage, :boolean

          xml do
            map_attribute "coverpage", to: :coverpage
            element "admonition"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "type", to: :type
            map_element "name", to: :name
            map_attribute "class", to: :block_class
            map_attribute "target", to: :target
            map_attribute "unnumbered", to: :unnumbered
            map_element "uri", to: :uri
            map_element "p", to: :paragraphs
            map_element "ul", to: :ul
            map_element "ol", to: :ol
            map_element "dl", to: :dl
            map_element "quote", to: :quote
            map_element "figure", to: :figure
            map_element "formula", to: :formula
            map_element "sourcecode", to: :sourcecode
            map_element "example", to: :example
            map_element "table", to: :table
            map_element "passthrough", to: :passthrough
            map_element "fmt-name", to: :fmt_name
          end
        end
      end
    end
  end
end
