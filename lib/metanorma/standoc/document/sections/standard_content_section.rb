# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    module Sections
      # A content section used for preface elements (abstract, foreword,
      # introduction, acknowledgements, executivesummary) and generic clauses
      # within preface.
      # Corresponds to isodoc.rnc `Content-Section`:
      #   Section-Attributes, type?, title?,
      #   ( BasicBlock*, content-subsection* )
      class ContentSection < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::BlockAttributes
        include Metanorma::Standoc::Document::PresentationAttributes

        # Section identity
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

        # Requirements / recommendations / permissions (NIST numbers those of
        # the executive summary apart: "Requirement ES-1")
        attribute :requirement,
                  Metanorma::Standoc::Document::Blocks::RequirementModel,
                  collection: true
        attribute :recommendation,
                  Metanorma::Standoc::Document::Blocks::RecommendationModel,
                  collection: true
        attribute :permission,
                  Metanorma::Standoc::Document::Blocks::PermissionModel,
                  collection: true

        # Nested content subsections (recursive)
        attribute :subsection, ContentSection, collection: true

        xml do
          element "clause"
          ordered

          Metanorma::Standoc::Document::SectionXmlMapping.apply_content_section_attributes(self)
          Metanorma::Standoc::Document::SectionXmlMapping.apply_content_section_elements(self)
        end
      end
    end
  end
end
