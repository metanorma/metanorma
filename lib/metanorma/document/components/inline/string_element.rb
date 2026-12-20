# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        # <string language="en"> inside a semx: one language's text of a
        # multilingual term name (GB writes the Chinese and English names
        # of a term as sibling strings, one of them often empty).
        class StringElement < Lutaml::Model::Serializable
          attribute :language, :string
          attribute :text, :string, collection: true

          xml do
            element "string"
            mixed_content
            map_attribute "language", to: :language
            map_content to: :text
          end
        end
      end
    end
  end
end
