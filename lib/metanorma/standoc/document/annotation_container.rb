# frozen_string_literal: true

require_relative "../../document/plan_support"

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
      # sibling fmt-annotation-body (isodoc's document_footnotes). The
      # mapping is added only where the plan hydrator keeps declared-model
      # children interpretive (#2170); older LutaML plan walks would
      # hydrate the declaring mapping class instead of the delegated data
      # class once the formerly-unmodeled document becomes walkable.
      plan_safe = Metanorma::Document::PlanSupport.declared_model_hydration?
      if plan_safe
        attribute :fmt_annotation_bodies,
                  Metanorma::Document::Components::Inline::FmtAnnotationBodyElement,
                  collection: true
      end

      xml do
        element "annotation-container"
        map_element "annotation", to: :annotations
        if plan_safe
          map_element "fmt-annotation-body", to: :fmt_annotation_bodies
        end
      end
    end
  end
end
