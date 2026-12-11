# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module Inline
        class SubElement < Lutaml::Model::Serializable
          attribute :content, :string
          attribute :sub, SubElement, collection: true
          # Emphasis inside a subscript, as in "HRC<sub><em>i</em></sub>".
          attribute :em, EmRawElement, collection: true
          attribute :strong, StrongRawElement, collection: true
          xml do
            element "sub"
            map_content to: :content
            map_element "sub", to: :sub
            map_element "em", to: :em
            map_element "strong", to: :strong
          end
        end
      end
    end
  end
end
