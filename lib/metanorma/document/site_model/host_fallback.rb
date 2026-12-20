# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # One static-host rewrite rule for the SPA deep-link fallback.
      class HostFallbackRewrite < Lutaml::Model::Serializable
        attribute :from, :string
        attribute :to, :string
        attribute :status, :integer, default: -> { 200 }

        key_value do
          map "from", to: :from
          map "to", to: :to
          map "status", to: :status
        end
      end

      # Deep-link fallback metadata for serving the SPA from a static host:
      # the fallback file, the not-found file, the start route and the
      # rewrite rules a static host maps to its rewrite configuration.
      class HostFallback < Lutaml::Model::Serializable
        attribute :fallback_file, :string
        attribute :not_found_file, :string
        attribute :start_route, :string
        attribute :base_path, :string
        attribute :rewrites, HostFallbackRewrite, collection: true,
                                                  default: -> { [] }

        key_value do
          map "fallback_file", to: :fallback_file
          map "not_found_file", to: :not_found_file, render_nil: false
          map "start_route", to: :start_route, render_nil: false
          map "base_path", to: :base_path, render_nil: false
          map "rewrites", to: :rewrites, render_empty: true
        end
      end
    end
  end
end
