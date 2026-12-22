# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      # Term sections give elaborated definitions of terms used in a
      # standardization document.
      #
      # Corresponds to isodoc.rnc:
      #   terms = element terms {
      #     Section-Attributes, title?,
      #     ( paragraph | ul )*,
      #     term+
      #   }
      class TermsSection < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::PresentationAttributes
        include Metanorma::Standoc::Document::PrefatoryBlocks

        attribute :id, :string
        attribute :type, :string
        attribute :number, :string
        attribute :obligation, :string
        attribute :inline_header, :boolean
        attribute :unnumbered, :boolean
        attribute :toc, :string
        attribute :class_attr, :string
        attribute :title,
                  Metanorma::Document::Components::Inline::TitleWithAnnotationElement

        # Clause sections nested inside terms (e.g. level definitions
        # under a "Learning outcomes" terms clause in IHO S5 guidelines).
        attribute :clause, ClauseSection, collection: true

        attribute :definitions,
                  Metanorma::Standoc::Document::Sections::DefinitionSection,
                  collection: true

        # Term entries
        attribute :terms,
                  Metanorma::Standoc::Document::Terms::Term,
                  collection: true
        attribute :term_sections,
                  "Metanorma::Standoc::Document::Sections::TermsSection",
                  collection: true

        xml do
          element "terms"
          ordered

          Metanorma::Standoc::Document::SectionXmlMapping.apply_content_section_attributes(self)

          map_element "title",            to: :title
          map_element "variant-title",    to: :variant_title
          map_element "fmt-title",        to: :fmt_title
          map_element "fmt-xref-label",   to: :fmt_xref_label
          Metanorma::Standoc::Document::PrefatoryBlocks.apply_mappings(self)
          map_element "definitions",      to: :definitions
          map_element "term",             to: :terms
          map_element "terms",            to: :term_sections
          map_element "clause",           to: :clause
          map_element "fmt-annotation-start", to: :fmt_annotation_start
          map_element "fmt-annotation-end",   to: :fmt_annotation_end
        end
      end
    end
  end
end
