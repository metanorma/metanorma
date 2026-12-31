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
          ordered

          Metanorma::Standoc::Document::SectionXmlMapping
            .apply_content_section_attributes(self)
          map_attribute "original-id", to: :original_id
          Metanorma::Standoc::Document::SectionXmlMapping
            .apply_content_section_elements(self)
          map_element "pagebreak", to: :pagebreak
        end
      end
    end
  end
end
