# frozen_string_literal: true

module Metanorma
  module Document
    module Relaton
      # A plain-text Relaton keyword: the semantic XML carries the keyword
      # text directly in the keyword element, while Relaton::Bib::Keyword's
      # mapping only carries the vocabulary child elements. The model records
      # built on this class serialize the legacy plain keyword form and keep
      # the structured children for keyword records that carry them.
      class Keyword < ::Relaton::Bib::Keyword
        attribute :content, :string

        xml do
          root "keyword"
          map_content to: :content
          map_element "vocab", to: :vocab
          map_element "taxon", to: :taxon
          map_element "vocabid", to: :vocabid
        end
      end
    end
  end
end
