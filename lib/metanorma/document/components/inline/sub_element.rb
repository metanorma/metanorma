# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class SubElement < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          attribute :content, :string, collection: true

          xml do
            element "sub"
            mixed_content
            map_content to: :content
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
