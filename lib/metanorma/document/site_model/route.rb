# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # A route in a model-driven site: the URL path, the static file path,
      # the view entries assigned to it and the layout metadata that produced
      # it. Routes are target-independent: the SPA bundle and the multipage
      # static output both serialize the same route table.
      class Route < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :file_path, :string
        attribute :layout_path, :string
        attribute :key, :string
        attribute :title, :string
        attribute :kind, :string
        attribute :entry_ids, :string, collection: true, default: -> { [] }
        attribute :primary_entry_id, :string
        attribute :variant, :string
        attribute :locale, :string
        attribute :language, :string
        attribute :edition, :string
        attribute :canonical, :boolean, default: -> { true }
        attribute :canonical_url, :string
        attribute :aliases, :string, collection: true, default: -> { [] }
        attribute :alternates, Alternate, collection: true, default: -> { [] }
        attribute :hreflang, :string
        attribute :html_dir, :string
        attribute :writing_mode, :string
        attribute :variant_route, SiteBundle::LocaleRoute
        attribute :data_chunk, :string

        key_value do
          map "path", to: :path
          map "file_path", to: :file_path
          map "layout_path", to: :layout_path
          map "key", to: :key, render_nil: false
          map "title", to: :title, render_nil: false
          map "kind", to: :kind, render_nil: false
          map "entry_ids", to: :entry_ids, render_empty: true
          map "primary_entry_id", to: :primary_entry_id, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "language", to: :language, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "canonical", to: :canonical
          map "canonical_url", to: :canonical_url, render_nil: false
          map "aliases", to: :aliases, render_empty: true
          map "alternates", to: :alternates, render_empty: true
          map "hreflang", to: :hreflang, render_nil: false
          map "html_dir", to: :html_dir, render_nil: false
          map "writing_mode", to: :writing_mode, render_nil: false
          map "variant_route", to: :variant_route, render_nil: false
          map "data_chunk", to: :data_chunk, render_nil: false
        end
      end
    end
  end
end
