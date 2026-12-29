# frozen_string_literal: true

module Metanorma
  module Document
    module Components
      module ReferenceElements
        # A reference to an index term, cross-referenced within an index as an
        # alternative index entry, either as a "see" or a "see also"
        # cross-reference. The primary/secondary/tertiary term elements name
        # the index term to be cross-referenced, and `<target>` names the
        # term it points at.
        class IndexXrefElement < Metanorma::Document::Components::EmptyElements::BasicElement
          attribute :also, :string
          attribute :primary, Metanorma::Document::Components::EmptyElements::IndexTermText
          attribute :secondary, Metanorma::Document::Components::EmptyElements::IndexTermText
          attribute :tertiary, Metanorma::Document::Components::EmptyElements::IndexTermText
          attribute :target, Metanorma::Document::Components::EmptyElements::IndexTermText

          xml do
            element "index-xref"
            map_attribute "also", to: :also
            map_element "primary", to: :primary
            map_element "secondary", to: :secondary
            map_element "tertiary", to: :tertiary
            map_element "target", to: :target
          end
        end
      end
    end
  end
end
