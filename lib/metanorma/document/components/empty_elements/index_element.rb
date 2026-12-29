# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module EmptyElements
        # Index term, defined as applying to the location in the text where
        # the index element appears, as a milestone.
        class IndexElement < Metanorma::Document::Components::EmptyElements::BasicElement
          attribute :to, :string
          attribute :primary, IndexTermText
          attribute :secondary, IndexTermText
          attribute :tertiary, IndexTermText

          xml do
            element "index"
            map_attribute "to", to: :to
            map_element "primary", to: :primary
            map_element "secondary", to: :secondary
            map_element "tertiary", to: :tertiary
          end
        end
      end
    end
  end
end
