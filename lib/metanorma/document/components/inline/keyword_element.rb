# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # A keyword, which may carry inline formatting.
        class KeywordElement < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          xml do
            element "keyword"
            mixed_content
            map_content to: :text
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
