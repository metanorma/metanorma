# frozen_string_literal: true

require_relative "activation"

module Metanorma
  module Html
    # The requires live inside the namespace so the module exists before
    # metanorma-core loads: metanorma-core self-registers metanorma-taste,
    # which requires this file back — when this file is the load entry, a
    # mid-load re-require would otherwise hand the taste gem a
    # Metanorma::Html that does not exist yet. The same re-require
    # registers the taste themes, so Theme must be loadable first: keep
    # the autoloads above the metanorma-core require.
    require "liquid"
    require "lutaml/model"
    require_relative "context"

    unless defined?(TEMPLATES_ROOT)
      TEMPLATES_ROOT = File.join(__dir__, "html", "templates").freeze

      Liquid::Environment.default.file_system = Liquid::LocalFileSystem.new(
        TEMPLATES_ROOT, "_%s.html.liquid"
      )
    end

    autoload :BaseRenderer, "metanorma/html/base_renderer"
    autoload :Concerns, "metanorma/html/concerns"
    autoload :Generator, "metanorma/html/generator"
    autoload :LabelProfile, "metanorma/html/label_profile"
    autoload :Labeller, "metanorma/html/labeller"
    autoload :RendererDelegation, "metanorma/html/renderer_delegation"
    autoload :Renderers, "metanorma/html/renderers"
    autoload :SiteChrome, "metanorma/html/site_chrome"
    autoload :SitePage, "metanorma/html/site_page"
    autoload :SvgLinks, "metanorma/html/svg_links"
    autoload :Theme, "metanorma/html/theme"
    autoload :ThemeLogo, "metanorma/html/theme_logo"
    autoload :ThemeLogoSlot, "metanorma/html/theme_logo_slot"
    autoload :AssetPipeline, "metanorma/html/asset_pipeline"
    autoload :Component, "metanorma/html/component"
    autoload :Drops, "metanorma/html/drops"
    autoload :StandardRenderer, "metanorma/html/standard_renderer"
    autoload :SourceHighlighter, "metanorma/html/source_highlighter"

    require_relative "../metanorma/core"

    # This module is a pure format adapter over the central flavor
    # registry (Metanorma.flavors). It contributes the HTML renderers
    # for the two model trees the harness ships — that is the extent of
    # its registration. Flavor gems register their own entries from
    # their load paths; nothing here knows a flavor.
    #
    # Lazy: the registry exists only on the flavor-table line of
    # metanorma-core. Requiring this gem must never depend on it —
    # seeds on first render, no-op without it.
    module_function

    # Publish this namespace's own constants as shareable data for
    # worker Ractors; called from the main Ractor's seal step.
    def publish_ractor_state!
      Metanorma::Core::RactorPublication.publish_constants!(self,
                                                             tolerant: true)
    end

    def seed_flavors!
      return unless defined?(Metanorma::Core::Flavors)

      Metanorma::Context.current.fetch(:metanorma_html_flavors_seeded) do
        Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
                                            name: :document,
                                            model_root: Metanorma::Document::Root,
                                            renderers: { html: BaseRenderer },
                                          ))
        Metanorma::Core::Flavors.register(Metanorma::Core::Flavor.new(
                                            name: :standoc,
                                            model_root: "Metanorma::Standoc::Document::Root",
                                            renderers: { html: StandardRenderer },
                                          ))
        true
      end
    end
  end
end
