# frozen_string_literal: true

require "json"

module Metanorma
  module Document
    # Static, versioned contract for the SPA data bundle. A bundle is a
    # plain serialized model deployable to any static host: routes, view
    # entries, navigation/variant indexes, search index, theme/profile
    # references, assets, redirects and site metadata. The runtime checks
    # its supported schema/contract versions before rendering.
    class SiteBundle < Lutaml::Model::Serializable
      autoload :Alternate, "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleCapabilities,
               "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleCapabilityCheck,
               "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleParity, "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleParityGroup,
               "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleRoute, "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleRouting, "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleRoutingPolicy,
               "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleSelector, "#{__dir__}/site_bundle/locale_variants"
      autoload :LocaleVariants, "#{__dir__}/site_bundle/locale_variants"
      autoload :AssetRef, "#{__dir__}/site_bundle/asset_ref"
      autoload :Compatibility, "#{__dir__}/site_bundle/compatibility"
      autoload :CompatibilityReport,
               "#{__dir__}/site_bundle/compatibility_report"
      autoload :Diagnostic, "#{__dir__}/site_bundle/diagnostic"
      autoload :NavigationEntry, "#{__dir__}/site_bundle/navigation_entry"
      autoload :NavigationTree, "#{__dir__}/site_bundle/navigation_tree"
      autoload :Redirect, "#{__dir__}/site_bundle/redirect"
      autoload :Route, "#{__dir__}/site_bundle/route"
      autoload :SearchDocument, "#{__dir__}/site_bundle/search_document"
      autoload :SearchIndex, "#{__dir__}/site_bundle/search_index"
      autoload :SiteMetadata, "#{__dir__}/site_bundle/site_metadata"
      autoload :ThemeProfileRef, "#{__dir__}/site_bundle/theme_profile_ref"
      autoload :ThemeTokens, "#{__dir__}/site_bundle/theme_tokens"
      autoload :VariantIndex, "#{__dir__}/site_bundle/variant_index"
      autoload :VariantValue, "#{__dir__}/site_bundle/variant_value"
      autoload :ViewEntry, "#{__dir__}/site_bundle/view_entry"

      SCHEMA_VERSION = "1.0"
      CONTRACT_VERSION = "1.0"

      attribute :schema_version, :string
      attribute :contract_version, :string
      attribute :metadata, SiteMetadata
      attribute :routes, Route, collection: true, default: -> { [] }
      attribute :view_entries, ViewEntry, collection: true, default: -> { [] }
      attribute :navigation, NavigationTree, collection: true, default: -> { [] }
      attribute :variants, VariantIndex, collection: true, default: -> { [] }
      attribute :locale_variants, LocaleVariants
      attribute :search, SearchIndex
      attribute :theme, ThemeProfileRef
      attribute :theme_tokens, ThemeTokens
      attribute :site_profile, Collection::SiteProfile
      attribute :profiles, ThemeProfileRef, collection: true, default: -> { [] }
      attribute :assets, AssetRef, collection: true, default: -> { [] }
      attribute :redirects, Redirect, collection: true, default: -> { [] }

      key_value do
        map "schema_version", to: :schema_version
        map "contract_version", to: :contract_version
        map "metadata", to: :metadata, render_nil: false
        map "routes", to: :routes, render_empty: true
        map "view_entries", to: :view_entries, render_empty: true
        map "navigation", to: :navigation, render_empty: true
        map "variants", to: :variants, render_empty: true
        map "locale_variants", to: :locale_variants, render_nil: false
        map "search", to: :search, render_nil: false
        map "theme", to: :theme, render_nil: false
        map "theme_tokens", to: :theme_tokens, render_nil: false
        map "site_profile", to: :site_profile, render_nil: false
        map "profiles", to: :profiles, render_empty: true
        map "assets", to: :assets, render_empty: true
        map "redirects", to: :redirects, render_empty: true
      end

      class << self
        def json_schema
          JsonSchema.build(
            self,
            schema_id: "https://metanorma.org/schemas/site-bundle.schema.json",
            title: "SiteBundle",
            description: "Static SPA site bundle contract.",
          )
        end

        def to_json_schema
          "#{JSON.pretty_generate(json_schema)}\n"
        end

        def compatibility_report(bundle, runtime_contract_version: CONTRACT_VERSION,
                                 runtime_schema_version: SCHEMA_VERSION)
          Compatibility.check(
            bundle,
            runtime_contract_version: runtime_contract_version,
            runtime_schema_version: runtime_schema_version,
          )
        end
      end

      def compatibility_report(runtime_contract_version: self.class::CONTRACT_VERSION,
                               runtime_schema_version: self.class::SCHEMA_VERSION)
        self.class.compatibility_report(
          self,
          runtime_contract_version: runtime_contract_version,
          runtime_schema_version: runtime_schema_version,
        )
      end
    end
  end
end
