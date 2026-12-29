# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # The rendered text of a cross-reference, citation, or name; it
        # carries the general inline vocabulary (formatting, tab, stem,
        # index terms).
        class DisplayTextElement < Lutaml::Model::Serializable
          include Inline::Vocabulary

          xml do
            element "display-text"
            mixed_content
            map_content to: :text
            Vocabulary::VocabularyXmlMapping.apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
