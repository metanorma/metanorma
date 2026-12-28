# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    # The document bibliography entry as the semantic XML carries it: the
    # Relaton bibitem (the bibliography SSOT) plus the document-level
    # citation anchor — the authored citation key the document's references
    # name, carried as the <bibitem anchor="..."> attribute; the element's
    # id stays the document-unique generated id.
    class ReferenceItem < ::Relaton::Bib::Bibitem
      model ::Relaton::Bib::ItemData

      attribute :anchor, :string

      xml do
        map_attribute "anchor", to: :anchor
      end
    end

    # The anchor accessor a Relaton ItemData gains when the document model
    # carries it as a ReferenceItem.
    module ReferenceAnchor
      attr_accessor :anchor
    end
  end
end
