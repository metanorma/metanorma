# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Lists
        # Definition term element, supporting inline content like stem, tt, etc.
        class DtElement < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :id, :string
          attribute :anchor, :string
          attribute :semx_id, :string
          attribute :p, "Metanorma::Document::Components::Paragraphs::ParagraphBlock",
                    collection: true
          attribute :content, :string, collection: true

          xml do
            element "dt"
            mixed_content
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_attribute "semx-id", to: :semx_id
            map_element "p", to: :p
            map_content to: :content
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
