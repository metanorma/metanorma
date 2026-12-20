# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A route in the static site: the URL path, the view entry it
      # renders and the data chunk that carries the route payload.
      class Route < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :title, :string
        attribute :kind, :string
        attribute :entry_id, :string
        attribute :variant, :string
        attribute :locale, :string
        attribute :edition, :string
        attribute :data_chunk, :string
        attribute :canonical, :boolean, default: -> { false }
        attribute :aliases, :string, collection: true, default: -> { [] }

        key_value do
          map "path", to: :path
          map "title", to: :title, render_nil: false
          map "kind", to: :kind, render_nil: false
          map "entry_id", to: :entry_id, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "data_chunk", to: :data_chunk, render_nil: false
          map "canonical", to: :canonical
          map "aliases", to: :aliases, render_empty: true
        end
      end
    end
  end
end
