# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    # The data object a ReferenceItem deserializes to: Relaton's bibitem
    # data with the document-level citation anchor and the presentation
    # fields the presentation XML adds to a bibitem.
    class ReferenceItemData < ::Relaton::Bib::ItemData
      attr_accessor :anchor, :biblio_tag, :semx_id, :suppress_identifier,
                    :hidden, :biblio_tag_display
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
      attribute :biblio_tag_display, ::Relaton::Bib::Docidentifier,
                singular_tolerance: :first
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

      # Hydrating a presentation XML: the display docidentifier is one of the
      # bibitem's <docidentifier> elements and stays in the Relaton collection
      # in document order; the trailing serialization attribute is set only
      # by the builder for resolved records.
      def self.from_xml(data, options = {})
        model = super
        if model.is_a?(ReferenceItem) || model.is_a?(ReferenceItemData)
          model.biblio_tag_display = nil
        end
        model
      end

      xml do
        map_attribute "anchor", to: :anchor
        map_attribute "semx-id", to: :semx_id
        map_attribute "suppress_identifier", to: :suppress_identifier
        map_attribute "hidden", to: :hidden
        map_element "biblio-tag", to: :biblio_tag
        map_element "docidentifier", to: :biblio_tag_display
        # The legacy emend_biblio_display_tag appends its docidentifier at
        # the end of the bibitem; keep that rule last in the mapping order
        # even though element mappings with the same name share one key.
        hash = elements_hash
        key = hash.keys.find do |candidate|
          Array(hash[candidate]).any? do |rule|
            rule.respond_to?(:to) && rule.to == :biblio_tag_display
          end
        end
        if key
          rules = Array(hash[key])
          trailing = rules.find { |r| r.to == :biblio_tag_display }
          remaining = rules.reject { |r| r.equal?(trailing) }
          hash[key] = remaining.size == 1 ? remaining.first : remaining
          hash[:"__trailing_docidentifier__"] = trailing
        end
      end
    end

    # The presentation accessors a Relaton ItemData gains when the document
    # model carries it as a ReferenceItem.
    module ReferenceAnchor
      attr_accessor :anchor, :biblio_tag, :semx_id, :suppress_identifier,
                    :hidden, :biblio_tag_display
    end
  end
end
