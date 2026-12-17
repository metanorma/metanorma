# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      # A floating title, outside of the clause hierarchy
      class FloatingTitle < Metanorma::Standoc::Document::Blocks::StandardBlockNoNotes
        # The title is the element's own inline content.
        include Metanorma::Document::Components::Inline::Vocabulary

        attribute :depth, :integer

        attribute :semx_id, :string
        attribute :original_id, :string
        attribute :autonum, :string
        attribute :displayorder, :integer

        xml do
          element "floating-title"
          mixed_content
          map_content to: :text
          Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
            .apply_inline_mappings(self)
          map_attribute "depth", to: :depth

          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
          map_attribute "autonum", to: :autonum
          map_attribute "displayorder", to: :displayorder
        end
      end
    end
  end
end
