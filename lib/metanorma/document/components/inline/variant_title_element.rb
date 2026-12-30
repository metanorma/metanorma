# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class VariantTitleElement < Lutaml::Model::Serializable
          include Inline::Vocabulary

          attribute :type, :string
          attribute :id, :string
          attribute :anchor, :string

          xml do
            element "variant-title"
            mixed_content
            map_attribute "type", to: :type
            map_attribute "id", to: :id
            map_attribute "anchor", to: :anchor
            map_content to: :text
            Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
