# frozen_string_literal: true

module Metanorma
  module Document
    class SiteBundle
      # A language alternate of a route or variant route: the hreflang tag,
      # the route path and (when resolved) the absolute href, plus the locale
      # it serves.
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

      # One shared-identity group of locale variants in the parity report.
      class LocaleParityGroup < Lutaml::Model::Serializable
        attribute :identity, :string
        attribute :anchor, :string
        attribute :locales, :string, collection: true, default: -> { [] }
        attribute :missing_locales, :string, collection: true,
                                             default: -> { [] }
        attribute :complete, :boolean, default: false
        attribute :node_ids, :string, collection: true, default: -> { [] }

        key_value do
          map "identity", to: :identity
          map "anchor", to: :anchor, render_nil: false
          map "locales", to: :locales, render_empty: true
          map "missing_locales", to: :missing_locales, render_empty: true
          map "complete", to: :complete
          map "node_ids", to: :node_ids, render_empty: true
        end
      end

      # The locale parity report (`green` when every shared identity covers
      # its required locales with identical anchors).
      class LocaleParity < Lutaml::Model::Serializable
        attribute :groups, LocaleParityGroup, collection: true,
                                              default: -> { [] }
        attribute :green, :boolean, default: false

        key_value do
          map "groups", to: :groups, render_empty: true
          map "green", to: :green
        end
      end

      # One script/direction render capability check of a locale variant
      # against its declared render profile.
      class LocaleCapabilityCheck < Lutaml::Model::Serializable
        attribute :identity, :string
        attribute :locale, :string
        attribute :profile, :string
        attribute :direction, :string
        attribute :script, :string
        attribute :bidi_required, :boolean, default: false
        attribute :vertical_required, :boolean, default: false
        attribute :semantic_punctuation_required, :boolean, default: false
        attribute :supported, :boolean, default: false
        attribute :missing_capabilities, :string, collection: true,
                                                  default: -> { [] }
        attribute :html_dir, :string
        attribute :writing_mode, :string

        key_value do
          map "identity", to: :identity
          map "locale", to: :locale
          map "profile", to: :profile, render_nil: false
          map "direction", to: :direction, render_nil: false
          map "script", to: :script, render_nil: false
          map "bidi_required", to: :bidi_required
          map "vertical_required", to: :vertical_required
          map "semantic_punctuation_required", to: :semantic_punctuation_required
          map "supported", to: :supported
          map "missing_capabilities", to: :missing_capabilities,
                                      render_empty: true
          map "html_dir", to: :html_dir, render_nil: false
          map "writing_mode", to: :writing_mode, render_nil: false
        end
      end

      # The script/direction capability report of the locale variants.
      class LocaleCapabilities < Lutaml::Model::Serializable
        attribute :checks, LocaleCapabilityCheck, collection: true,
                                                  default: -> { [] }
        attribute :valid, :boolean, default: false

        key_value do
          map "checks", to: :checks, render_empty: true
          map "valid", to: :valid
        end
      end

      # The per-variant route and hreflang policy of the site output.
      class LocaleRoutingPolicy < Lutaml::Model::Serializable
        attribute :route_template, :string
        attribute :symbolic_route_template, :string
        attribute :hreflang_field, :string
        attribute :include_script, :boolean, default: false
        attribute :x_default, :string
        attribute :latest_segment, :string
        attribute :prerelease_segment, :string
        attribute :default_locale, :string

        key_value do
          map "route_template", to: :route_template, render_nil: false
          map "symbolic_route_template", to: :symbolic_route_template,
                                        render_nil: false
          map "hreflang_field", to: :hreflang_field, render_nil: false
          map "include_script", to: :include_script
          map "x_default", to: :x_default, render_nil: false
          map "latest_segment", to: :latest_segment, render_nil: false
          map "prerelease_segment", to: :prerelease_segment,
                                    render_nil: false
          map "default_locale", to: :default_locale, render_nil: false
        end
      end

      # One routed locale variant: the derived path, hreflang tag, canonical
      # flag and alternates of one variant in the site output.
      class LocaleRoute < Lutaml::Model::Serializable
        attribute :identity, :string
        attribute :locale, :string
        attribute :language, :string
        attribute :script, :string
        attribute :direction, :string
        attribute :edition, :string
        attribute :prerelease, :boolean, default: false
        attribute :path, :string
        attribute :hreflang, :string
        attribute :canonical, :boolean, default: true
        attribute :profile, :string
        attribute :alternates, Alternate, collection: true, default: -> { [] }

        key_value do
          map "identity", to: :identity, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "language", to: :language, render_nil: false
          map "script", to: :script, render_nil: false
          map "direction", to: :direction, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "prerelease", to: :prerelease
          map "path", to: :path, render_nil: false
          map "hreflang", to: :hreflang, render_nil: false
          map "canonical", to: :canonical
          map "profile", to: :profile, render_nil: false
          map "alternates", to: :alternates, render_empty: true
        end
      end

      # A symbolic selector route (latest / latest-prerelease) resolved to a
      # concrete locale variant route.
      class LocaleSelector < Lutaml::Model::Serializable
        attribute :identity, :string
        attribute :selector, :string
        attribute :segment, :string
        attribute :locale, :string
        attribute :edition, :string
        attribute :prerelease, :boolean, default: false
        attribute :path, :string
        attribute :target_path, :string

        key_value do
          map "identity", to: :identity, render_nil: false
          map "selector", to: :selector, render_nil: false
          map "segment", to: :segment, render_nil: false
          map "locale", to: :locale, render_nil: false
          map "edition", to: :edition, render_nil: false
          map "prerelease", to: :prerelease
          map "path", to: :path, render_nil: false
          map "target_path", to: :target_path, render_nil: false
        end
      end

      # The variant routing view of the site output: policy, per-variant
      # routes and symbolic selector routes.
      class LocaleRouting < Lutaml::Model::Serializable
        attribute :policy, LocaleRoutingPolicy
        attribute :routes, LocaleRoute, collection: true, default: -> { [] }
        attribute :selectors, LocaleSelector, collection: true,
                                              default: -> { [] }
        attribute :valid, :boolean, default: false

        key_value do
          map "policy", to: :policy, render_nil: false
          map "routes", to: :routes, render_empty: true
          map "selectors", to: :selectors, render_empty: true
          map "valid", to: :valid
        end
      end

      # The locale variants view of the site model — locale parity on shared
      # identity, script/direction render capability checks and per-variant
      # routing (the derive transform's `locale_variants` report).
      class LocaleVariants < Lutaml::Model::Serializable
        attribute :parity, LocaleParity
        attribute :capabilities, LocaleCapabilities
        attribute :routing, LocaleRouting

        key_value do
          map "parity", to: :parity, render_nil: false
          map "capabilities", to: :capabilities, render_nil: false
          map "routing", to: :routing, render_nil: false
        end

        def green?
          parity.nil? || parity.green == true
        end

        def valid?
          (parity.nil? || parity.green == true) &&
            (capabilities.nil? || capabilities.valid == true) &&
            (routing.nil? || routing.valid == true)
        end
      end
    end
  end
end
