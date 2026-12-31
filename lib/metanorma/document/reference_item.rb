# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    # The data object a ReferenceItem deserializes to: Relaton's bibitem
    # data with the document-level citation anchor and the presentation
    # fields the presentation XML adds to a bibitem.
    class ReferenceItemData < ::Relaton::Bib::ItemData
      attr_accessor :anchor, :biblio_tag, :semx_id, :suppress_identifier,
                    :hidden
    end

    # The document bibliography entry as the semantic XML carries it: the
    # Relaton bibitem (the bibliography SSOT) plus the document-level
    # citation anchor — the authored citation key the document's references
    # name, carried as the <bibitem anchor="..."> attribute; the element's
    # id stays the document-unique generated id. The formatted reference is
    # the document's formatted-string model, which carries the mixed inline
    # content of the presentation XML.
    class ReferenceItem < ::Relaton::Bib::Bibitem
      model ReferenceItemData

      attribute :anchor, :string
      attribute :semx_id, :string
      attribute :suppress_identifier, :boolean
      attribute :hidden, :boolean
      attribute :biblio_tag,
                Metanorma::Document::Components::Inline::BiblioTagElement
      # Upstream documents carry several <formattedref> elements per
      # bibitem; keep the leading one, as Relaton's own bibitem does.
      attribute :formattedref,
                Metanorma::Document::Components::DataTypes::FormattedString,
                singular_tolerance: :first

      # The item class's from_xml dispatches only within Relaton's own
      # namespace; a document reference parses its own mapping.
      def self.namespace
        ::Relaton::Bib
      end

      xml do
        map_attribute "anchor", to: :anchor
        map_attribute "semx-id", to: :semx_id
        map_attribute "suppress_identifier", to: :suppress_identifier
        map_attribute "hidden", to: :hidden
        map_element "biblio-tag", to: :biblio_tag
      end
    end

    # The presentation accessors a Relaton ItemData gains when the document
    # model carries it as a ReferenceItem.
    module ReferenceAnchor
      attr_accessor :anchor, :biblio_tag, :semx_id, :suppress_identifier,
                    :hidden
    end
  end
end
