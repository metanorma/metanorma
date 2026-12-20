# frozen_string_literal: true

module Metanorma
  module Document
    class SiteModel
      # Site-level metadata, independent of the serialization target.
      class Metadata < Lutaml::Model::Serializable
        attribute :title, :string
        attribute :description, :string
        attribute :site_name, :string
        attribute :language, :string
        attribute :direction, :string
        attribute :base_url, :string
        attribute :base_path, :string
        attribute :start_route, :string
        attribute :keywords, :string, collection: true, default: -> { [] }
        attribute :edit_url, :string

        key_value do
          map "title", to: :title, render_nil: false
          map "description", to: :description, render_nil: false
          map "site_name", to: :site_name, render_nil: false
          map "language", to: :language, render_nil: false
          map "direction", to: :direction, render_nil: false
          map "base_url", to: :base_url, render_nil: false
          map "base_path", to: :base_path, render_nil: false
          map "start_route", to: :start_route, render_nil: false
          map "keywords", to: :keywords, render_empty: true
          map "edit_url", to: :edit_url, render_nil: false
        end

        # Root-relative URL for a file below the site output root, including
        # the deployment base path.
        def href_for(relative)
          rel = relative.to_s.sub(%r{\A/+}, "")
          base = base_path.to_s.sub(%r{/+\z}, "")
          return "/#{rel}" if base.empty?

          rel.empty? ? "#{base}/" : "#{base}/#{rel}"
        end
      end

      # Structured metadata emitted as JSON-LD by the static serializer.
      class StructuredData < Lutaml::Model::Serializable
        attribute :context, :string, default: -> { "https://schema.org" }
        attribute :schema_type, :string, default: -> { "WebSite" }
        attribute :name, :string
        attribute :url, :string
        attribute :description, :string
        attribute :in_language, :string
        attribute :keywords, :string, collection: true, default: -> { [] }

        key_value do
          map "@context", to: :context
          map "@type", to: :schema_type
          map "name", to: :name, render_nil: false
          map "url", to: :url, render_nil: false
          map "description", to: :description, render_nil: false
          map "inLanguage", to: :in_language, render_nil: false
          map "keywords", to: :keywords, render_empty: true
        end
      end

      # One URL in the sitemap.
      class SitemapEntry < Lutaml::Model::Serializable
        attribute :path, :string
        attribute :url, :string
        attribute :alternates, Alternate, collection: true, default: -> { [] }

        key_value do
          map "path", to: :path
          map "url", to: :url, render_nil: false
          map "alternates", to: :alternates, render_empty: true
        end
      end

      # Sitemap metadata derived from the route table.
      class Sitemap < Lutaml::Model::Serializable
        attribute :base_url, :string
        attribute :entries, SitemapEntry, collection: true, default: -> { [] }

        key_value do
          map "base_url", to: :base_url, render_nil: false
          map "entries", to: :entries, render_empty: true
        end
      end

      # Robots policy metadata derived from site settings.
      class Robots < Lutaml::Model::Serializable
        attribute :user_agent, :string, default: -> { "*" }
        attribute :allow, :string, collection: true, default: -> { [] }
        attribute :disallow, :string, collection: true, default: -> { [] }
        attribute :sitemap_url, :string

        key_value do
          map "user_agent", to: :user_agent
          map "allow", to: :allow, render_empty: true
          map "disallow", to: :disallow, render_empty: true
          map "sitemap_url", to: :sitemap_url, render_nil: false
        end
      end

      # The not-found route metadata shared by both site targets.
      class NotFound < Lutaml::Model::Serializable
        attribute :route, :string
        attribute :file_path, :string
        attribute :title, :string
        attribute :description, :string

        key_value do
          map "route", to: :route
          map "file_path", to: :file_path
          map "title", to: :title, render_nil: false
          map "description", to: :description, render_nil: false
        end
      end
    end
  end
end
