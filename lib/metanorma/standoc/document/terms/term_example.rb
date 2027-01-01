# frozen_string_literal: true

module Metanorma
  module Standoc
    module Document
      module Terms
        # Example within a term entry. Wraps block children (`p`, lists) and
        # the presentation rendering channels (`fmt-name`, `fmt-xref-label`).
        class TermExample < Lutaml::Model::Serializable
          attribute :id, :string
          attribute :anchor, :string
          attribute :semx_id, :string
          attribute :autonum, :string
          # The number, and the subsequence of numbers, the author set by hand.
          attribute :number, :string
          attribute :subsequence, :string
          attribute :p, Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                    collection: true
          attribute :ol, Metanorma::Document::Components::Lists::OrderedList,
                    collection: true
          attribute :ul, Metanorma::Document::Components::Lists::UnorderedList,
                    collection: true
          attribute :dl, Metanorma::Document::Components::Lists::DefinitionList
          attribute :formula,
                    Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
                    collection: true
          attribute :table, Metanorma::Document::Components::Tables::TableBlock,
                    collection: true
          attribute :figure,
                    Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
                    collection: true
          attribute :sourcecode,
                    Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                    collection: true
          attribute :name, Metanorma::Document::Components::Inline::NameWithIdElement,
                    collection: true
          attribute :fmt_xref_label,
                    Metanorma::Document::Components::Inline::FmtXrefLabelElement,
                    collection: true
          attribute :fmt_name, Metanorma::Document::Components::Inline::FmtNameElement

          xml do
            element "termexample"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_attribute "autonum", to: :autonum, render_empty: true
            map_attribute "number", to: :number
            map_attribute "subsequence", to: :subsequence
            map_element "name", to: :name
            map_element "p", to: :p
            map_element "ol", to: :ol
            map_element "ul", to: :ul
            map_element "dl", to: :dl
            map_element "formula", to: :formula
            map_element "table", to: :table
            map_element "figure", to: :figure
            map_element "sourcecode", to: :sourcecode
            map_element "fmt-xref-label", to: :fmt_xref_label
            map_element "fmt-name", to: :fmt_name
          end
        end
      end
    end
  end
end
