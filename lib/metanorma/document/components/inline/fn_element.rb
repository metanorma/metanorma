# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class FnElement < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :anchor, :string
          attribute :language, :string
          attribute :reference, :string
          attribute :hiddenref, :boolean
          attribute :target, :string
          attribute :semx_id, :string
          attribute :original_reference, :string
          attribute :p, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :ul, "Metanorma::Document::Components::Lists::UnorderedList",
                    collection: true
          attribute :ol, "Metanorma::Document::Components::Lists::OrderedList",
                    collection: true
          attribute :table, "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true
          attribute :formula,
                    "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true
          attribute :dl, "Metanorma::Document::Components::Lists::DefinitionList",
                    collection: true
          attribute :note, "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true
          attribute :sourcecode,
                    "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true
          attribute :example,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          attribute :quote,
                    "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
                    collection: true
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          attribute :admonition,
                    "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                    collection: true
          attribute :fmt_source,
                    "Metanorma::Document::Components::Inline::FmtSourceElement",
                    collection: true
          attribute :fmt_fn_label, "Metanorma::Document::Components::Inline::FmtFnLabelElement"

          # The block children a footnote can hold, by element name.
          BLOCKS = %w[p formula ul ol table dl note sourcecode example quote
                      figure admonition].freeze

          # The order a footnote's blocks were written in, for the footnote
          # list. element_order stays empty: text extractors walk it, and a
          # footnote's body must not read as part of the heading holding it.
          def block_order
            @element_order
          end

          def element_order
            nil
          end

          # Every block of the footnote as [name, block] pairs, in the order
          # they were written. Blocks with no recorded order (a footnote
          # built in code) follow in BLOCKS order, so none is dropped.
          def blocks
            queues = BLOCKS.to_h { |name| [name, Array(public_send(name)).dup] }
            written = Array(block_order).filter_map do |element|
              block = queues[element.name]&.shift
              [element.name, block] if block
            end
            written + BLOCKS.flat_map do |name|
              queues[name].map { |block| [name, block] }
            end
          end

          xml do
            element "fn"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "language", to: :language
            map_attribute "reference", to: :reference
            map_attribute "hiddenref", to: :hiddenref
            map_attribute "target", to: :target
            map_attribute "semx-id", to: :semx_id
            map_attribute "original-reference", to: :original_reference
            map_element "p", to: :p
            map_element "ul", to: :ul
            map_element "ol", to: :ol
            map_element "table", to: :table
            map_element "formula", to: :formula
            map_element "dl", to: :dl
            map_element "note", to: :note
            map_element "sourcecode", to: :sourcecode
            map_element "example", to: :example
            map_element "quote", to: :quote
            map_element "figure", to: :figure
            map_element "admonition", to: :admonition
            map_element "fmt-source", to: :fmt_source
            map_element "fmt-fn-label", to: :fmt_fn_label
          end
        end
      end
    end
  end
end
