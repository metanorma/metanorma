# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module EmptyElements
        # The inline content of an index term (`<primary>`,
        # `<secondary>`, `<tertiary>`): text with the inline formatting
        # vocabulary (a term can carry a `<stem>`, `<em>`, ...).
        class IndexTermText < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          xml do
            element "primary"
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
