# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # One indexed document in the static search index.
      class SearchDocument < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :route, :string
        attribute :title, :string
        attribute :kind, :string
        attribute :variant, :string
        attribute :headings, :string, collection: true, default: -> { [] }
        attribute :excerpt, :string
        attribute :facets, :hash, default: -> { {} }

        key_value do
          map "id", to: :id
          map "route", to: :route
          map "title", to: :title, render_nil: false
          map "kind", to: :kind, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "headings", to: :headings, render_empty: true
          map "excerpt", to: :excerpt, render_nil: false
          map "facets", to: :facets, render_empty: true
        end
      end
    end
  end
end
