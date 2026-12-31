# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Lists
        # List block.
        class List < Metanorma::Document::Components::Blocks::BasicBlock
          attribute :listitem, "Metanorma::Document::Components::Lists::ListItem",
                    collection: true
          attribute :note,
                    Metanorma::Document::Components::Blocks::NoteBlock, collection: true
          attribute :sources,
                    Metanorma::Document::Components::ReferenceElements::SourceElement,
                    collection: true
          attribute :id, :string
          attribute :anchor, :string
          # The list title, and its rendered form in presentation XML.
          attribute :name,
                    Metanorma::Document::Components::Inline::NameWithIdElement
          attribute :fmt_name,
                    Metanorma::Document::Components::Inline::FmtNameElement

          xml do
            element "list"
            ordered
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_element "name", to: :name
            map_element "fmt-name", to: :fmt_name
            map_element "li", to: :listitem
            map_element "source", to: :sources
            map_element "note", to: :note
          end
        end
      end
    end
  end
end
