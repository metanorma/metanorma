# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module AncillaryBlocks
        # Pre-formatted blocks are wrappers for text to be rendered with fixed-width typeface, and preserving
        # spaces including line breaks. They are intended for a restricted number of functions, most typically
        # ASCII Art (which is still in prominent use in some standards documents), and computer output. In
        # most cases, Sourcecode blocks are more appropriate in markup, as it is more clearly motivated
        # semantically.
        class LiteralBlock < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :id, :string
          attribute :anchor, :string
          attribute :alt, :string
          attribute :align, :string
          attribute :name, Metanorma::Document::Components::Inline::NameWithIdElement
          attribute :note, "Metanorma::Document::Components::Blocks::NoteBlock",
                    collection: true

          xml do
            element "pre"
            mixed_content
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "alt", to: :alt
            map_attribute "align", to: :align
            map_content to: :text
            map_element "name", to: :name
            map_element "note", to: :note
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(self)
          end

          # The block's own text, without its child elements.
          def content
            Array(text).join
          end
        end
      end
    end
  end
end
