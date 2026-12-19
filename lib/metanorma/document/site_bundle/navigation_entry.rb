# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # One node in a navigation tree.
      class NavigationEntry < Lutaml::Model::Serializable
        attribute :label, :string
        attribute :title, :string
        attribute :route, :string
        attribute :kind, :string
        attribute :numbering, :string
        attribute :description, :string
        attribute :identifier, :string
        attribute :doctype, :string
        attribute :status, :string
        attribute :edition, :string
        attribute :date, :string
        attribute :children, NavigationEntry, collection: true,
                                              default: -> { [] }

        key_value do
          map "label", to: :label
          map "title", to: :title, render_nil: false
          map "route", to: :route, render_nil: false
          map "kind", to: :kind, render_nil: false
          map "numbering", to: :numbering, render_nil: false
          map "description", to: :description, render_nil: false
          map "identifier", to: :identifier, render_nil: false
          map "doctype", to: :doctype, render_nil: false
          map "status", to: :status, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "date", to: :date, render_nil: false
          map "children", to: :children, render_empty: true
        end
      end
    end
  end
end
