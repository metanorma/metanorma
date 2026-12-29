# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Document
    # The formatted reference as the semantic XML carries it: the Relaton
    # formattedref content with the format attribute the document grammar
    # states (the relaton-bib model drops it on ingest, relaton-bib#94).
    class FormattedReference < ::Relaton::Bib::Formattedref
      attribute :format, :string

      xml do
        root "formattedref"
        map_attribute "format", to: :format
        map_all to: :content
      end
    end
  end
end
