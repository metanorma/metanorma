# frozen_string_literal: true

module Metanorma
  module Document
    module Collection
      # Site routing policy model.
      class RoutingPolicy < Lutaml::Model::Serializable
        HTML_EXTENSION_STYLES = %w[default drop indexify].freeze

        attribute :html_extension_style, :string, default: "default"
        attribute :trailing_slash, :boolean, default: false
        attribute :case_sensitive, :boolean, default: false
        attribute :latest_segment, :string, default: "latest"
        attribute :prerelease_segment, :string, default: "latest-prerelease"

        yaml do
          map "html_extension_style", to: :html_extension_style
          map "trailing_slash", to: :trailing_slash
          map "case_sensitive", to: :case_sensitive
          map "latest_segment", to: :latest_segment
          map "prerelease_segment", to: :prerelease_segment
        end

        json do
          map "html_extension_style", to: :html_extension_style
          map "trailing_slash", to: :trailing_slash
          map "case_sensitive", to: :case_sensitive
          map "latest_segment", to: :latest_segment
          map "prerelease_segment", to: :prerelease_segment
        end
      end

      # A static redirect from one route to another.
      class Redirect < Lutaml::Model::Serializable
        attribute :from, :string
        attribute :to, :string
        attribute :status, :integer, default: 301
        attribute :reason, :string

        yaml do
          map "from", to: :from
          map "to", to: :to
          map "status", to: :status
          map "reason", to: :reason, render_nil: false
        end

        json do
          map "from", to: :from
          map "to", to: :to
          map "status", to: :status
          map "reason", to: :reason, render_nil: false
        end
      end

      # Site settings block in the static rendering configuration.
      class SiteSettings < Lutaml::Model::Serializable
        include HashDefaults

        attribute :base_url, :string
        attribute :base_path, :string
        attribute :start_route, :string
        attribute :routing_policy, RoutingPolicy
        attribute :redirects, Redirect, collection: true, default: -> { [] }
        attribute :nav_override, :string
        hash_attribute :search
        hash_attribute :feeds
        hash_attribute :metadata
        attribute :edit_url, :string

        yaml do
          map "base_url", to: :base_url
          map "base_path", to: :base_path
          map "start_route", to: :start_route
          map "routing_policy", to: :routing_policy
          map "redirects", to: :redirects
          map "nav_override", to: :nav_override
          map "search", to: :search
          map "feeds", to: :feeds
          map "metadata", to: :metadata
          map "edit_url", to: :edit_url
        end

        json do
          map "base_url", to: :base_url
          map "base_path", to: :base_path
          map "start_route", to: :start_route
          map "routing_policy", to: :routing_policy
          map "redirects", to: :redirects
          map "nav_override", to: :nav_override
          map "search", to: :search
          map "feeds", to: :feeds
          map "metadata", to: :metadata
          map "edit_url", to: :edit_url
        end
      end
    end
  end
end
