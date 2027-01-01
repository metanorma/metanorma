# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A view entry: a node reference with derived presentation context
      # and the route that renders it.
      class ViewEntry < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :route, :string
        attribute :title, :string
        attribute :node_type, :string
        attribute :variant, :string
        attribute :locale, :string
        attribute :edition, :string
        attribute :parent_id, :string
        attribute :ancestors, :string, collection: true, default: -> { [] }
        attribute :hreflang, :string
        attribute :html_dir, :string
        attribute :writing_mode, :string
        attribute :alternates, Alternate, collection: true, default: -> { [] }
        attribute :variant_route, LocaleRoute

        key_value do
          map "id", to: :id
          map "route", to: :route
          map "title", to: :title, render_nil: false
          map "node_type", to: :node_type, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "parent_id", to: :parent_id, render_nil: false
          map "ancestors", to: :ancestors, render_empty: true
          map "hreflang", to: :hreflang, render_nil: false
          map "html_dir", to: :html_dir, render_nil: false
          map "writing_mode", to: :writing_mode, render_nil: false
          map "alternates", to: :alternates, render_empty: false
          map "variant_route", to: :variant_route, render_nil: false
        end
      end
    end
  end
end
