# frozen_string_literal: true

module Metanorma
  module Standoc::Document
    class AnnotationContainer < Lutaml::Model::Serializable
      # A review annotation. Its body is block content (p, ul, ol, dl, note,
      # table, ...): each kind has its own collection from BlockAttributes,
      # and #blocks (OrderedContent) gives them all in element order.
      class Annotation < Lutaml::Model::Serializable
        include Metanorma::Standoc::Document::BlockAttributes
        include Metanorma::Standoc::Document::OrderedContent

        attribute :id, :string
        attribute :anchor, :string
        attribute :reviewer, :string
        attribute :from, :string
        attribute :to, :string
        attribute :type, :string
        attribute :date, :string
        attribute :semx_id, :string

        xml do
          element "annotation"
          ordered
          map_attribute "id", to: :id
          map_attribute "anchor", to: :anchor
          map_attribute "reviewer", to: :reviewer
          map_attribute "from", to: :from
          map_attribute "to", to: :to
          map_attribute "type", to: :type
          map_attribute "date", to: :date
          map_attribute "semx-id", to: :semx_id
          Metanorma::Standoc::Document::BlockXmlMapping
            .apply_block_mappings(self)
        end
      end

      attribute :annotations, Annotation, collection: true
      # Presentation XML mirrors each annotation's rendered body as a
      # sibling fmt-annotation-body (isodoc's document_footnotes).
      attribute :fmt_annotation_bodies,
                Metanorma::Document::Components::Inline::FmtAnnotationBodyElement,
                collection: true

      xml do
        element "annotation-container"
        map_element "annotation", to: :annotations
        map_element "fmt-annotation-body", to: :fmt_annotation_bodies
      end
    end
  end
end
