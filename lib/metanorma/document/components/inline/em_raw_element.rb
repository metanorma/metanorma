# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # Emphasised raw text: accepts the full inline vocabulary as
        # children (footnotes, links, nested formatting, math) so no
        # inline payload inside <em> is dropped at parse time.
        class EmRawElement < Lutaml::Model::Serializable
          include Metanorma::Document::Components::Inline::Vocabulary

          # One language's part of a bilingual title, in a formatted reference.
          attribute :string, "Metanorma::Document::Components::DataTypes::FormattedString",
                    collection: true

          xml do
            element "em"
            mixed_content
            map_content to: :text
            map_element "string", to: :string
            Metanorma::Document::Components::Inline::Vocabulary::VocabularyXmlMapping
              .apply_inline_mappings(self)
          end
        end
      end
    end
  end
end
