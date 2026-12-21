# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class FmtIdentifierElement < Lutaml::Model::Serializable
          include RenderedDisplay
          include Metanorma::Document::Components::Inline::Vocabulary

          xml do
            element "fmt-identifier"
            mixed_content
            map_content to: :text
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
