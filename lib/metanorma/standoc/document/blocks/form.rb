# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Blocks
      # Input form, for use under HTML.
      class Form < Metanorma::Standoc::Document::Blocks::StandardBlockNoNotes
        attribute :id, :string
        attribute :name, :string
        attribute :action, :string
        attribute :class_attr, :string
        attribute :text,
                  Metanorma::Document::Components::TextElements::TextElement, collection: true
        attribute :input, Metanorma::Standoc::Document::Elements::FormInput,
                  collection: true
        attribute :label, Metanorma::Standoc::Document::Elements::Label,
                  collection: true
        attribute :select, Metanorma::Standoc::Document::Elements::Select,
                  collection: true
        attribute :textarea, Metanorma::Standoc::Document::Elements::Textarea,
                  collection: true
        attribute :p, Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                  collection: true
        attribute :table, Metanorma::Document::Components::Tables::TableBlock,
                  collection: true

        xml do
          element "form"
          # controls and their labels only make sense in document order
          ordered
          map_attribute "id", to: :id
          map_attribute "name", to: :name
          map_attribute "action", to: :action
          map_attribute "class", to: :class_attr
          map_element "text", to: :text
          map_element "input", to: :input
          map_element "label", to: :label
          map_element "select", to: :select
          map_element "textarea", to: :textarea
          map_element "p", to: :p
          map_element "table", to: :table
        end
      end
    end
  end
end
