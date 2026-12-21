# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class TtElement < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :text, :string, collection: true

          xml do
            element "tt"
            mixed_content
            map_content to: :text
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
