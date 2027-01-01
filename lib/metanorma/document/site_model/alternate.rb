# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # A language alternate for a route, derived from node identity variants
      # or the locale-variant routing policy.
      class Alternate < Lutaml::Model::Serializable
        attribute :hreflang, :string
        attribute :path, :string
        attribute :href, :string
        attribute :locale, :string

        key_value do
          map "hreflang", to: :hreflang
          map "path", to: :path
          map "href", to: :href, render_nil: false
          map "locale", to: :locale, render_nil: false
        end
      end
    end
  end
end
