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
      end
    end
  end
end

# The formatted reference of a bibliography entry keeps the entry's inline
# anchors as <bookmark> elements (legacy formattedref markup); relaton-bib's
# sanitizer admits the basicdoc inline set without bookmark and unwraps it.
begin
  require "relaton/bib/sanitizer"
rescue LoadError
  # relaton-bib without the sanitizer has nothing to extend
end

if defined?(::Relaton::Bib::Sanitizer::ALLOWED) &&
    !::Relaton::Bib::Sanitizer::ALLOWED.include?("bookmark")
  allowed = (::Relaton::Bib::Sanitizer::ALLOWED + ["bookmark"]).freeze
  ::Relaton::Bib::Sanitizer.send(:remove_const, :ALLOWED)
  ::Relaton::Bib::Sanitizer.const_set(:ALLOWED, allowed)
end
