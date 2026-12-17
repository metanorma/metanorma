# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # Site-level metadata carried by the bundle.
      class SiteMetadata < Lutaml::Model::Serializable
        attribute :title, :string
        attribute :description, :string
        attribute :site_name, :string
        attribute :language, :string
        attribute :direction, :string
        attribute :base_url, :string
        attribute :start_route, :string
        attribute :keywords, :string, collection: true, default: -> { [] }

        key_value do
          map "title", to: :title
          map "description", to: :description, render_nil: false
          map "site_name", to: :site_name, render_nil: false
          map "language", to: :language, render_nil: false
          map "direction", to: :direction, render_nil: false
          map "base_url", to: :base_url, render_nil: false
          map "start_route", to: :start_route, render_nil: false
          map "keywords", to: :keywords, render_empty: true
        end
      end
    end
  end
end
