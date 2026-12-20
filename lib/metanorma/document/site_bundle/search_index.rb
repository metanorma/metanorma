# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # The static search index consumed by the SPA.
      class SearchIndex < Lutaml::Model::Serializable
        attribute :documents, SearchDocument, collection: true,
                                              default: -> { [] }
        attribute :facets, :hash, default: -> { {} }

        key_value do
          map "documents", to: :documents, render_empty: true
          map "facets", to: :facets, render_empty: true
        end
      end
    end
  end
end
