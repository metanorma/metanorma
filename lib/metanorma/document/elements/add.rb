# frozen_string_literal: true

module Metanorma
  module Document
    module Elements
      # Inserted text of a change mark (an amendment's added words).
      # Mixed content: its text and inline markup are document content.
      class Add < Metanorma::Document::Components::EmptyElements::BasicElement
        include Metanorma::Document::Components::Inline::Vocabulary

        attribute :text, :string, collection: true
        attribute :semx_id, :string
        attribute :original_id, :string

        xml do
          element "add"
          mixed_content
          map_content to: :text
          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
          Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
        end
      end
    end
  end
end
