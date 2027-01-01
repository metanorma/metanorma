# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # A breadcrumb step for a view entry. Ancestors that are themselves
      # selected entries carry their route; grouping ancestors do not.
      class Breadcrumb < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :kind, :string
        attribute :title, :string
        attribute :route, :string

        key_value do
          map "id", to: :id
          map "kind", to: :kind, render_nil: false
          map "title", to: :title, render_nil: false
          map "route", to: :route, render_nil: false
        end
      end

      # A resolved outgoing link from a view entry to another node. The route
      # is nil when the target is not routed by this site model.
      class Link < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :target, :string
        attribute :title, :string
        attribute :route, :string

        key_value do
          map "type", to: :type, render_nil: false
          map "target", to: :target, render_nil: false
          map "title", to: :title, render_nil: false
          map "route", to: :route, render_nil: false
        end
      end

      # A view entry as projected into a site: the node reference, derived
      # context and the route that renders it. Entries refer to the same
      # graph nodes; they never slice or duplicate content.
      class ViewEntry < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :route, :string
        attribute :title, :string
        attribute :node_type, :string
        attribute :variant, :string
        attribute :locale, :string
        attribute :edition, :string
        attribute :address, :string
        attribute :anchor, :string
        attribute :numbering, :string
        attribute :level, :integer
        attribute :parent_id, :string
        attribute :ancestors, :string, collection: true, default: -> { [] }
        attribute :breadcrumb, Breadcrumb, collection: true, default: -> { [] }
        attribute :description, :string
        attribute :links, Link, collection: true, default: -> { [] }
        attribute :canonical_identity, :string
        attribute :payload, Collection::PayloadReference
        attribute :content, Content
        attribute :hreflang, :string
        attribute :html_dir, :string
        attribute :writing_mode, :string
        attribute :alternates, Alternate, collection: true, default: -> { [] }
        attribute :variant_route, SiteBundle::LocaleRoute
        # A fragment entry whose node has no counterpart in any payload
        # model tree: marked rather than rendered as an empty page.
        attribute :omitted, :boolean
        # The payload member this entry resolves from: its own payload ref,
        # or the nearest ancestor's. Internal routing key for sliced writes
        # (not part of the serialized site model contract).
        attribute :payload_key, :string

        key_value do
          map "id", to: :id
          map "route", to: :route
          map "title", to: :title, render_nil: false
          map "node_type", to: :node_type, render_nil: false
          map "variant", to: :variant, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "address", to: :address, render_nil: false
          map "anchor", to: :anchor, render_nil: false
          map "numbering", to: :numbering, render_nil: false
          map "level", to: :level, render_nil: false
          map "parent_id", to: :parent_id, render_nil: false
          map "ancestors", to: :ancestors, render_empty: true
          map "breadcrumb", to: :breadcrumb, render_empty: true
          map "description", to: :description, render_nil: false
          map "links", to: :links, render_empty: true
          map "canonical_identity", to: :canonical_identity, render_nil: false
          map "payload", to: :payload, render_nil: false
          map "content", to: :content, render_nil: false
          map "hreflang", to: :hreflang, render_nil: false
          map "html_dir", to: :html_dir, render_nil: false
          map "writing_mode", to: :writing_mode, render_nil: false
          map "alternates", to: :alternates, render_empty: false
          map "variant_route", to: :variant_route, render_nil: false
          map "omitted", to: :omitted, render_nil: false
        end
      end
    end
  end
end
