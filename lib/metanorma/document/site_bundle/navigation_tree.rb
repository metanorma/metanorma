# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A named navigation tree, optionally scoped to a variant.
      class NavigationTree < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :title, :string
        attribute :variant, :string
        attribute :entries, NavigationEntry, collection: true,
                                             default: -> { [] }

        key_value do
          map "id", to: :id
          map "title", to: :title, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "entries", to: :entries, render_empty: true
        end
      end
    end
  end
end
