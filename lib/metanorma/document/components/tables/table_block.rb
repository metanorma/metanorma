# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Tables
        class TableBlock < Metanorma::Document::Components::Blocks::BasicBlock
          attribute :id, :string
          attribute :anchor, :string
          attribute :deviation, :string
          attribute :name, Metanorma::Document::Components::Inline::NameWithIdElement
          attribute :unnumbered, :boolean
          attribute :subsequence, :string
          attribute :alt, :string
          attribute :summary, :string
          attribute :uri, :string
          attribute :semx_id, :string
          attribute :autonum, :string
          attribute :displayorder, :integer
          attribute :colgroup, ColGroupElement
          attribute :thead, TableHeadSection
          attribute :tbody, TableBodySection
          attribute :tfoot, TableFootSection
          attribute :note, Metanorma::Document::Components::Blocks::NoteBlock,
                    collection: true
          attribute :dl, Metanorma::Document::Components::Lists::DefinitionList
          attribute :key, Metanorma::Document::Components::AncillaryBlocks::KeyElement
          attribute :example,
                    Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
                    collection: true
          attribute :sourcecode,
                    Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
                    collection: true
          attribute :sources,
                    Metanorma::Document::Components::ReferenceElements::SourceElement,
                    collection: true

          attribute :fmt_name, Metanorma::Document::Components::Inline::FmtNameElement
          attribute :fmt_xref_label,
                    Metanorma::Document::Components::Inline::FmtXrefLabelElement, collection: true
          attribute :fmt_footnote_container, Metanorma::Document::Components::Inline::FmtFootnoteContainerElement,
                    collection: true
          attribute :bookmark, Metanorma::Document::Components::IdElements::Bookmark,
                    collection: true
          attribute :index, Metanorma::Document::Components::EmptyElements::IndexElement,
                    collection: true

          attribute :width, :string
          attribute :align, :string
          attribute :class_attr, :string
          attribute :json_type, :string

          def json_type
            "table"
          end

          json do
            map "type", to: :json_type
            map "id", to: :id
            map "anchor", to: :anchor
            map "name", to: :name
          end

          xml do
            element "table"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "deviation", to: :deviation
            map_attribute "unnumbered", to: :unnumbered
            map_attribute "subsequence", to: :subsequence
            map_attribute "alt", to: :alt
            map_attribute "summary", to: :summary
            map_attribute "uri", to: :uri
            map_attribute "width", to: :width
            map_attribute "align", to: :align
            map_attribute "class", to: :class_attr
            map_attribute "semx-id", to: :semx_id
            map_attribute "autonum", to: :autonum
            map_attribute "displayorder", to: :displayorder
            map_element "colgroup", to: :colgroup
            map_element "name", to: :name
            map_element "thead", to: :thead
            map_element "tbody", to: :tbody
            map_element "tfoot", to: :tfoot
            map_element "key", to: :key
            map_element "note", to: :note
            map_element "dl", to: :dl
            map_element "example", to: :example
            map_element "sourcecode", to: :sourcecode
            map_element "source", to: :sources
            map_element "fmt-name", to: :fmt_name
            map_element "fmt-xref-label", to: :fmt_xref_label
            map_element "fmt-footnote-container", to: :fmt_footnote_container
            map_element "index", to: :index
            map_element "bookmark", to: :bookmark
          end
        end
      end
    end
  end
end
