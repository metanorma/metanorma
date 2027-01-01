# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Blocks
        # Note block: paragraphs and the other blocks a note may carry.
        class NoteBlock < BasicBlockNoNotes
          attribute :content, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true

          attribute :formula,
                    "Metanorma::Document::Components::AncillaryBlocks::FormulaBlock",
                    collection: true

          attribute :dl,
                    "Metanorma::Document::Components::Lists::DefinitionList"

          attribute :ul,
                    "Metanorma::Document::Components::Lists::UnorderedList",
                    collection: true
          attribute :ol,
                    "Metanorma::Document::Components::Lists::OrderedList",
                    collection: true

          attribute :admonition,
                    "Metanorma::Document::Components::MultiParagraph::AdmonitionBlock",
                    collection: true
          attribute :quote,
                    "Metanorma::Document::Components::MultiParagraph::QuoteBlock",
                    collection: true

          attribute :sourcecode,
                    "Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock",
                    collection: true

          # Not in the NoteBody grammar, but present in real presentation
          # XML (a UN figure "Source" note holding a literal block, which
          # Asciidoctor emits as a figure) and rendered by the old HTML.
          attribute :example,
                    "Metanorma::Document::Components::AncillaryBlocks::ExampleBlock",
                    collection: true
          attribute :figure,
                    "Metanorma::Document::Components::AncillaryBlocks::FigureBlock",
                    collection: true
          attribute :table,
                    "Metanorma::Document::Components::Tables::TableBlock",
                    collection: true

          # Presentation XML wraps the note body in a semx slice
          # (<note><semx element="note"><p>…</p></semx></note>).
          attribute :semx, "Metanorma::Document::Components::Inline::SemxElement",
                    collection: true

          attribute :json_type, :string
          attribute :type_attr, :string
          attribute :language, :string
          attribute :format, :string
          attribute :semx_id, :string
          attribute :autonum, :string
          attribute :unnumbered, :boolean
          attribute :number, :string
          attribute :subsequence, :string

          def json_type
            "note"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "content", to: :content
          end

          attribute :anchor, :string

          attribute :remove_in_rfc, :boolean

          attribute :name, Metanorma::Document::Components::Inline::NameWithIdElement,
                    collection: true

          attribute :fmt_xref_label,
                    Metanorma::Document::Components::Inline::FmtXrefLabelElement, collection: true
          attribute :fmt_name, Metanorma::Document::Components::Inline::FmtNameElement

          attribute :coverpage, :boolean

          xml do
            map_attribute "coverpage", to: :coverpage
            element "note"
            ordered
            map_attribute "type", to: :type_attr
            map_attribute "language", to: :language
            map_attribute "format", to: :format
            map_attribute "semx-id", to: :semx_id
            map_attribute "autonum", to: :autonum, render_empty: true
            map_attribute "unnumbered", to: :unnumbered
            map_attribute "number", to: :number
            map_attribute "subsequence", to: :subsequence
            map_attribute "anchor", to: :anchor
            map_attribute "removeInRFC", to: :remove_in_rfc
            map_element "name", to: :name
            map_element "p", to: :content
            map_element "formula", to: :formula
            %w[dl ul ol].each { |list| map_element list, to: list.to_sym }
            map_element "quote", to: :quote
            map_element "admonition", to: :admonition
            map_element "sourcecode", to: :sourcecode
            map_element "example", to: :example
            map_element "figure", to: :figure
            map_element "table", to: :table
            map_element "semx", to: :semx
            map_element "fmt-xref-label", to: :fmt_xref_label
            map_element "fmt-name", to: :fmt_name
          end
        end
      end
    end
  end
end
