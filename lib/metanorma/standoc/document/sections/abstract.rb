# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      # Abstract of the document.
      class Abstract < Metanorma::Standoc::Document::Sections::ContentSection
        attribute :original_id, :string
        attribute :pagebreak,
                  Metanorma::Document::Components::EmptyElements::PageBreakElement,
                  collection: true

        xml do
          element "abstract"

          map_attribute "semx-id", to: :semx_id
          map_attribute "original-id", to: :original_id
          map_attribute "displayorder", to: :displayorder
          map_element "pagebreak", to: :pagebreak
        end
      end
    end
  end
end
