# frozen_string_literal: true

module Metanorma
  module Document
    # Target-independent model of a site: routes, view entries, derived
    # navigation and variant indexes, redirects, search index, assets,
    # sitemap/robots/not-found metadata, structured metadata and diagnostics.
    # It is built from a collection graph, a view selection and an output
    # layout. The two site serializers below consume the same model: one
    # emits a static SPA bundle, the other multipage static HTML.
    class SiteModel < Lutaml::Model::Serializable
      autoload :Alternate, "metanorma/document/site_model/alternate"
      autoload :Route, "metanorma/document/site_model/route"
      autoload :Breadcrumb, "metanorma/document/site_model/view_entry"
      autoload :Link, "metanorma/document/site_model/view_entry"
      autoload :ViewEntry, "metanorma/document/site_model/view_entry"
      autoload :Content, "metanorma/document/site_model/content"
      autoload :Heading, "metanorma/document/site_model/content"
      autoload :HeadingExtractor,
               "metanorma/document/site_model/heading_extractor"
      autoload :Metadata, "metanorma/document/site_model/auxiliary"
      autoload :StructuredData, "metanorma/document/site_model/auxiliary"
      autoload :SitemapEntry, "metanorma/document/site_model/auxiliary"
      autoload :Sitemap, "metanorma/document/site_model/auxiliary"
      autoload :Robots, "metanorma/document/site_model/auxiliary"
      autoload :NotFound, "metanorma/document/site_model/auxiliary"
      autoload :HostFallbackRewrite,
               "metanorma/document/site_model/host_fallback"
      autoload :HostFallback, "metanorma/document/site_model/host_fallback"
      autoload :RouteChunk, "metanorma/document/site_model/emitted_file"
      autoload :AssetManifest, "metanorma/document/site_model/emitted_file"
      autoload :EmittedFile, "metanorma/document/site_model/emitted_file"
      autoload :EmitResult, "metanorma/document/site_model/emitted_file"
      autoload :ProfileAsset, "metanorma/document/site_model/profile_asset"
      autoload :ModelWalker, "metanorma/document/site_model/model_walker"
      autoload :ContentEnhancements,
               "metanorma/document/site_model/content_enhancements"
      autoload :ContentLinkResolver,
               "metanorma/document/site_model/content_link_resolver"
      autoload :ContentIndex, "metanorma/document/site_model/content_index"
      autoload :PayloadCatalog, "metanorma/document/site_model/payload_catalog"
      autoload :ContentRenderer,
               "metanorma/document/site_model/content_renderer"
      autoload :SpaRuntime, "metanorma/document/site_model/spa_runtime"
      autoload :SiteRuntime, "metanorma/document/site_model/site_runtime"
      autoload :Builder, "metanorma/document/site_model/builder"
      autoload :FileWriter, "metanorma/document/site_model/file_writer"
      autoload :RenderHelpers, "metanorma/document/site_model/render_helpers"
      autoload :SpaSerializer, "metanorma/document/site_model/spa_serializer"
      autoload :StaticSerializer,
               "metanorma/document/site_model/static_serializer"
      autoload :PdfSerializer,
               "metanorma/document/site_model/pdf_serializer"
      autoload :DocumentSerializer,
               "metanorma/document/site_model/document_serializer"

      SCHEMA_VERSION = "1.0"
      CONTRACT_VERSION = SiteBundle::CONTRACT_VERSION

      # Binary files extracted from embedded data URIs during content
      # rendering; emitted by the serializers alongside other assets.
      attr_accessor :embedded_files

      attribute :schema_version, :string, default: SCHEMA_VERSION
      attribute :contract_version, :string, default: CONTRACT_VERSION
      attribute :view_name, :string
      attribute :layout_name, :string
      attribute :metadata, Metadata
      attribute :routes, Route, collection: true, default: -> { [] }
      attribute :view_entries, ViewEntry, collection: true,
                                          default: -> { [] }
      attribute :navigation, SiteBundle::NavigationTree, collection: true,
                                                         default: -> { [] }
      attribute :variants, SiteBundle::VariantIndex, collection: true,
                                                     default: -> { [] }
      attribute :locale_variants, SiteBundle::LocaleVariants
      attribute :redirects, SiteBundle::Redirect, collection: true,
                                                  default: -> { [] }
      attribute :search, SiteBundle::SearchIndex
      attribute :assets, SiteBundle::AssetRef, collection: true,
                                               default: -> { [] }
      attribute :theme, SiteBundle::ThemeProfileRef
      attribute :theme_tokens, SiteBundle::ThemeTokens
      attribute :site_profile, Collection::SiteProfile
      attribute :theme_profile, Collection::ThemeProfile
      attribute :profile_assets, ProfileAsset, collection: true,
                                               default: -> { [] }
      attribute :profiles, SiteBundle::ThemeProfileRef, collection: true,
                                                        default: -> { [] }
      attribute :sitemap, Sitemap
      attribute :robots, Robots
      attribute :not_found, NotFound
      attribute :structured_data, StructuredData
      attribute :diagnostics, Collection::Diagnostic, collection: true,
                                                      default: -> { [] }

      key_value do
        map "schema_version", to: :schema_version
        map "contract_version", to: :contract_version
        map "view_name", to: :view_name, render_nil: false
        map "layout_name", to: :layout_name, render_nil: false
        map "metadata", to: :metadata, render_nil: false
        map "routes", to: :routes, render_empty: true
        map "view_entries", to: :view_entries, render_empty: true
        map "navigation", to: :navigation, render_empty: true
        map "variants", to: :variants, render_empty: true
        map "locale_variants", to: :locale_variants, render_nil: false
        map "redirects", to: :redirects, render_empty: true
        map "search", to: :search, render_nil: false
        map "assets", to: :assets, render_empty: true
        map "theme", to: :theme, render_nil: false
        map "theme_tokens", to: :theme_tokens, render_nil: false
        map "site_profile", to: :site_profile, render_nil: false
        map "theme_profile", to: :theme_profile, render_nil: false
        map "profile_assets", to: :profile_assets, render_empty: true
        map "profiles", to: :profiles, render_empty: true
        map "sitemap", to: :sitemap, render_nil: false
        map "robots", to: :robots, render_nil: false
        map "not_found", to: :not_found, render_nil: false
        map "structured_data", to: :structured_data, render_nil: false
        map "diagnostics", to: :diagnostics, render_empty: true
      end

      class << self
        def build(**)
          Builder.new(**).build
        end
      end

      def valid?
        diagnostics.none?(&:error?)
      end

      def errors
        diagnostics.select(&:error?)
      end

      def warnings
        diagnostics.select(&:warning?)
      end

      def error_codes
        errors.map(&:code)
      end

      def route_for_entry(entry_id)
        routes.find { |route| route.entry_ids.include?(entry_id.to_s) }
      end

      def route_by_path(path)
        routes.find { |route| route.path == path.to_s }
      end

      def entry(entry_id)
        view_entries.find { |entry| entry.id == entry_id.to_s }
      end

      def entries_for_route(route)
        ids = route.entry_ids
        ids.filter_map { |id| entry(id) }
      end

      # Structural consistency checks that hold for any SiteModel,
      # independent of how it was built.
      def consistency_diagnostics
        duplicate_route_diagnostics +
          duplicate_entry_diagnostics +
          route_entry_diagnostics +
          orphan_entry_diagnostics
      end

      def duplicate_route_diagnostics
        findings = []
        routes.map(&:path).tally.each do |path, count|
          next if count < 2

          findings << diagnostic(
            "duplicate_route",
            "Duplicate route path '#{path}'",
            path,
            { "path" => path, "count" => count },
          )
        end
        findings
      end

      def duplicate_entry_diagnostics
        findings = []
        view_entries.map(&:id).tally.each do |id, count|
          next if count < 2

          findings << diagnostic(
            "duplicate_view_entry",
            "Duplicate view entry '#{id}' in the same site model",
            id,
            { "entry_id" => id, "count" => count },
          )
        end
        findings
      end

      def route_entry_diagnostics
        entry_ids = view_entries.map(&:id)
        entry_routes = view_entries.to_h { |entry| [entry.id, entry.route] }
        routes.flat_map do |route|
          route.entry_ids.flat_map do |entry_id|
            route_entry_findings(route, entry_id, entry_ids, entry_routes)
          end
        end
      end

      def route_entry_findings(route, entry_id, entry_ids, entry_routes)
        unless entry_ids.include?(entry_id)
          return [diagnostic(
            "dangling_route_entry",
            "Route '#{route.path}' references unknown entry '#{entry_id}'",
            route.path,
            { "route" => route.path, "entry_id" => entry_id },
          )]
        end
        return [] if entry_routes[entry_id] == route.path

        [diagnostic(
          "route_entry_mismatch",
          "Entry '#{entry_id}' is mapped to '#{entry_routes[entry_id]}' " \
          "but listed on route '#{route.path}'",
          entry_id,
          {
            "entry_id" => entry_id,
            "entry_route" => entry_routes[entry_id],
            "route" => route.path,
          },
        )]
      end

      def orphan_entry_diagnostics
        route_paths = routes.map(&:path)
        view_entries.filter_map do |entry|
          next if entry.omitted
          next if route_paths.include?(entry.route)

          diagnostic(
            "orphan_view_entry",
            "View entry '#{entry.id}' references unknown route " \
            "'#{entry.route}'",
            entry.route.to_s,
            { "entry_id" => entry.id, "route" => entry.route },
          )
        end
      end

      def compatibility_report(
        runtime_contract_version: SiteBundle::CONTRACT_VERSION,
        runtime_schema_version: SiteBundle::SCHEMA_VERSION
      )
        SiteBundle::Compatibility.check(
          self,
          runtime_contract_version: runtime_contract_version,
          runtime_schema_version: runtime_schema_version,
        )
      end

      private

      def diagnostic(code, message, subject, details = {})
        Collection::Diagnostic.new(
          code: code,
          severity: "error",
          message: message,
          subject: subject.to_s,
          details: details,
        )
      end
    end
  end
end
