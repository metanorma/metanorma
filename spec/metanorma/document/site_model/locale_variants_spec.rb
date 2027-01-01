# frozen_string_literal: true

require "spec_helper"
require "json"

# M4 locale variants wired into the site model: the model-level
# locale_variants view (parity, script/direction capabilities and per-variant
# routing) and the per-entry derived variant_route / hreflang / alternates /
# html_dir / writing_mode reach the SiteModel and the SPA/static serializers.
RSpec.describe "SiteModel locale variants (M4)" do
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:bundle) { Metanorma::Document::SiteBundle }
  let(:collection) { Metanorma::Document::Collection }

  let(:identity) { "urn:collection:s4#section:100" }
  let(:locales) { %w[en fr es ar mn] }

  def direction_for(locale)
    return "rtl" if locale == "ar"
    return "ttb" if locale == "mn"

    "ltr"
  end

  def script_for(locale)
    return "Arab" if locale == "ar"
    return "Mong" if locale == "mn"

    "Latn"
  end

  def profile_for(locale)
    return "rtl" if locale == "ar"
    return "vertical" if locale == "mn"

    "default"
  end

  def variant_for(locale)
    collection::Variant.new(
      edition: "4.10.0", locale: locale, language: locale,
      script: script_for(locale), stage: "in-force",
      direction: direction_for(locale),
    )
  end

  let(:nodes) do
    locales.map do |locale|
      collection::InformationNode.new(
        id: "s4-section-100-#{locale}", kind: "section",
        title: "Section 100 (#{locale})",
        identity: collection::Identity.new(
          canonical: identity, aliases: [], content_hash: "hash-#{locale}",
        ),
        variant: variant_for(locale),
        metadata: {
          "anchor" => "s-100", "render_profile" => profile_for(locale),
        },
      )
    end
  end

  def site_settings(base_url: "https://example.org", base_path: nil)
    collection::SiteSettings.new(base_url: base_url, base_path: base_path)
  end

  def build_model(site: site_settings, graph: nil, **options)
    site_model.build(
      graph: graph || collection::Graph.new(nodes: nodes),
      view: collection::View.new(
        name: "site-pages",
        query: collection::NodeQuery.new(kind: "section"),
      ),
      layout: collection::OutputLayout.new(
        name: "site-routes", strategy: "one-entry-per-route",
        path_template: "{slug}.html",
      ),
      site: site, collection: "s4", edition: "4.10.0", **options,
    )
  end

  def m4_path(locale)
    "s4-section-100-en/#{locale}.html"
  end

  def m4_alternates
    locales.map do |locale|
      { "hreflang" => locale, "path" => m4_path(locale), "locale" => locale }
    end + [{ "hreflang" => "x-default", "path" => m4_path("en"),
              "locale" => "en" }]
  end

  def m4_variant_route(locale)
    {
      "identity" => identity,
      "locale" => locale,
      "language" => locale,
      "script" => script_for(locale),
      "direction" => direction_for(locale),
      "edition" => "4.10.0",
      "prerelease" => false,
      "path" => m4_path(locale),
      "hreflang" => locale,
      "canonical" => locale == "en",
      "profile" => profile_for(locale),
      "alternates" => m4_alternates,
    }
  end

  def locale_variants_hash
    {
      "parity" => {
        "groups" => [
          {
            "identity" => identity,
            "anchor" => "s-100",
            "locales" => locales.sort,
            "missing_locales" => [],
            "complete" => true,
            "node_ids" => nodes.map(&:id),
          },
        ],
        "green" => true,
      },
      "capabilities" => {
        "checks" => [
          {
            "identity" => identity, "locale" => "ar", "profile" => "rtl",
            "direction" => "rtl", "script" => "Arab",
            "bidi_required" => true, "vertical_required" => false,
            "semantic_punctuation_required" => true, "supported" => true,
            "missing_capabilities" => [], "html_dir" => "rtl",
            "writing_mode" => "horizontal-tb",
          },
          {
            "identity" => identity, "locale" => "mn", "profile" => "vertical",
            "direction" => "ttb", "script" => "Mong",
            "bidi_required" => false, "vertical_required" => true,
            "semantic_punctuation_required" => true, "supported" => true,
            "missing_capabilities" => [], "html_dir" => "ltr",
            "writing_mode" => "vertical-rl",
          },
        ],
        "valid" => true,
      },
      "routing" => {
        "policy" => {
          "route_template" => "{identity}/{locale}.html",
          "symbolic_route_template" => "{identity}/{locale}/{selector}.html",
          "hreflang_field" => "locale",
          "include_script" => false,
          "x_default" => "en",
          "latest_segment" => "latest",
          "prerelease_segment" => "latest-prerelease",
          "default_locale" => "en",
        },
        "routes" => locales.map { |locale| m4_variant_route(locale) },
        "selectors" => [
          {
            "identity" => identity,
            "selector" => "latest",
            "segment" => "latest",
            "locale" => "en",
            "edition" => "4.10.0",
            "prerelease" => false,
            "path" => "s4-section-100-en/latest.html",
            "target_path" => m4_path("en"),
          },
        ],
        "valid" => true,
      },
    }
  end

  def entry_derived
    nodes.to_h do |node|
      locale = node.variant.locale
      [
        node.id,
        {
          "hreflang" => locale,
          "html_dir" => locale == "ar" ? "rtl" : "ltr",
          "writing_mode" => locale == "mn" ? "vertical-rl" : "horizontal-tb",
          "alternates" => m4_alternates,
          "variant_route" => m4_variant_route(locale),
        },
      ]
    end
  end

  describe "builder wiring" do
    it "applies the locale_variants view and entry-derived fields" do
      model = build_model(locale_variants: locale_variants_hash,
                          entry_derived: entry_derived)
      expect(model).to be_valid
      expect(model.locale_variants).to be_a(bundle::LocaleVariants)
      expect(model.locale_variants.green?).to be(true)
      expect(model.locale_variants.valid?).to be(true)

      routes = model.routes.to_h { |route| [route.locale, route] }
      expect(routes["en"].hreflang).to eq("en")
      expect(routes["en"].language).to eq("en")
      expect(routes["en"].canonical).to be(true)
      expect(routes["fr"].canonical).to be(false)
      expect(routes["ar"].html_dir).to eq("rtl")
      expect(routes["ar"].writing_mode).to eq("horizontal-tb")
      expect(routes["mn"].html_dir).to eq("ltr")
      expect(routes["mn"].writing_mode).to eq("vertical-rl")
      expect(routes["en"].variant_route.path)
        .to eq("/s4-section-100-en.html")

      alternates = routes["en"].alternates
      expect(alternates.map(&:hreflang))
        .to contain_exactly("en", "fr", "es", "ar", "mn", "x-default")
      french = alternates.find { |item| item.hreflang == "fr" }
      expect(french.path).to eq("/s4-section-100-fr.html")
      expect(french.locale).to eq("fr")
      expect(french.href).to eq("https://example.org/s4-section-100-fr.html")
      default = alternates.find { |item| item.hreflang == "x-default" }
      expect(default.path).to eq("/s4-section-100-en.html")
      expect(default.href).to eq("https://example.org/s4-section-100-en.html")

      routing_paths = model.locale_variants.routing.routes.map(&:path)
      expect(routing_paths).to contain_exactly(
        *locales.map { |locale| "/s4-section-100-#{locale}.html" }
      )
      selector = model.locale_variants.routing.selectors.first
      expect(selector.path).to eq("/s4-section-100-en/latest.html")
      expect(selector.target_path).to eq("/s4-section-100-en.html")

      arabic = model.entry("s4-section-100-ar")
      expect(arabic.hreflang).to eq("ar")
      expect(arabic.html_dir).to eq("rtl")
      expect(arabic.writing_mode).to eq("horizontal-tb")
      expect(arabic.variant_route.path).to eq("/s4-section-100-ar.html")
      expect(arabic.alternates.map(&:hreflang)).to include("x-default")

      sitemap_entry = model.sitemap.entries
                           .find { |item| item.path == "/s4-section-100-ar.html" }
      expect(sitemap_entry.alternates.map(&:hreflang)).to include("x-default")
    end

    it "matches routing routes to entries when only the view is supplied" do
      model = build_model(locale_variants: locale_variants_hash)
      expect(model).to be_valid
      routes = model.routes.to_h { |route| [route.locale, route] }
      expect(routes["ar"].html_dir).to eq("rtl")
      expect(routes["mn"].writing_mode).to eq("vertical-rl")
      expect(routes["en"].hreflang).to eq("en")
      expect(routes["en"].canonical).to be(true)
      expect(routes["fr"].canonical).to be(false)
      expect(routes["mn"].alternates.map(&:hreflang))
        .to contain_exactly("en", "fr", "es", "ar", "mn", "x-default")
      expect(routes["mn"].alternates.find { |a| a.hreflang == "ar" }.path)
        .to eq("/s4-section-100-ar.html")
      expect(routes["mn"].variant_route).not_to be_nil

      entry = model.entry("s4-section-100-mn")
      expect(entry.hreflang).to eq("mn")
      expect(entry.html_dir).to eq("ltr")
      expect(entry.writing_mode).to eq("vertical-rl")
      expect(entry.variant_route.path).to eq("/s4-section-100-mn.html")
      expect(entry.alternates.map(&:hreflang)).to include("x-default")
    end

    it "synthesizes the locale_variants routing view from derived entries" do
      model = build_model(entry_derived: entry_derived)
      expect(model).to be_valid
      view = model.locale_variants
      expect(view).to be_a(bundle::LocaleVariants)
      expect(view.parity).to be_nil
      expect(view.capabilities).to be_nil
      expect(view.routing.routes.map(&:path)).to contain_exactly(
        *locales.map { |locale| "/s4-section-100-#{locale}.html" }
      )
      expect(view.routing.routes.map(&:locale)).to contain_exactly(*locales)
      expect(view.valid?).to be(true)
      route = model.routes.find { |item| item.locale == "ar" }
      expect(route.html_dir).to eq("rtl")
      expect(route.variant_route.locale).to eq("ar")
    end

    it "rejects an unsupported locale_variants input" do
      expect do
        build_model(locale_variants: "not-a-view")
      end.to raise_error(ArgumentError, /locale_variants/)
    end

    it "leaves models without locale variants unchanged" do
      model = build_model
      expect(model).to be_valid
      expect(model.locale_variants).to be_nil
      route = model.routes.first
      expect(route.hreflang).to be_nil
      expect(route.html_dir).to be_nil
      expect(route.writing_mode).to be_nil
      expect(route.variant_route).to be_nil
      expect(route.to_hash).not_to have_key("hreflang")
      expect(route.to_hash).not_to have_key("variant_route")
      entry = model.entry(route.primary_entry_id)
      expect(entry.hreflang).to be_nil
      expect(entry.to_hash).not_to have_key("html_dir")
      expect(model.to_hash).not_to have_key("locale_variants")
    end
  end

  describe "StaticSerializer" do
    let(:model) do
      build_model(locale_variants: locale_variants_hash,
                  entry_derived: entry_derived)
    end
    let(:files) do
      site_model::StaticSerializer.new(model).emit.files.to_h do |file|
        [file.path, file.content]
      end
    end

    it "renders the derived direction, language and writing mode" do
      arabic = files["s4-section-100-ar.html"]
      expect(arabic).to include(
        '<html lang="ar" dir="rtl" data-writing-mode="horizontal-tb">',
      )
      expect(arabic).not_to include("writing-mode:")

      mongolian = files["s4-section-100-mn.html"]
      expect(mongolian).to include(
        '<html lang="mn" dir="ltr" data-writing-mode="vertical-rl" ' \
        'style="writing-mode: vertical-rl;">',
      )
    end

    it "emits the derived alternates including x-default in the head" do
      arabic = files["s4-section-100-ar.html"]
      expect(arabic).to include(
        '<link rel="alternate" hreflang="fr" ' \
        'href="https://example.org/s4-section-100-fr.html">',
      )
      expect(arabic).to include(
        '<link rel="alternate" hreflang="x-default" ' \
        'href="https://example.org/s4-section-100-en.html">',
      )
    end

    it "emits static redirect stubs for the symbolic selector routes" do
      selector = files["s4-section-100-en/latest.html"]
      expect(selector).to include('http-equiv="refresh"')
      expect(selector).to include("url=/s4-section-100-en.html")
      expect(selector).to include(
        '<link rel="canonical" href="/s4-section-100-en.html"',
      )
      expect(files["s4-section-100-en.html"]).not_to include(
        'http-equiv="refresh"',
      )
    end

    it "prefixes the selector redirect and alternates with the base path" do
      base_model = build_model(
        site: site_settings(base_path: "/demo"),
        locale_variants: locale_variants_hash,
        entry_derived: entry_derived,
      )
      base_files = site_model::StaticSerializer.new(base_model).emit.files
                             .to_h { |file| [file.path, file.content] }
      selector = base_files["s4-section-100-en/latest.html"]
      expect(selector).to include("url=/demo/s4-section-100-en.html")
      arabic = base_files["s4-section-100-ar.html"]
      expect(arabic).to include(
        '<link rel="alternate" hreflang="fr" ' \
        'href="https://example.org/demo/s4-section-100-fr.html">',
      )
    end
  end

  describe "SpaSerializer" do
    let(:model) do
      build_model(locale_variants: locale_variants_hash,
                  entry_derived: entry_derived)
    end
    let(:result) { site_model::SpaSerializer.new(model).emit }
    let(:files) do
      result.files.to_h { |file| [file.path, file.content] }
    end
    let(:parsed) { JSON.parse(files["site-bundle.json"]) }

    it "carries the locale_variants view into the site bundle" do
      view = parsed["locale_variants"]
      expect(view["parity"]["green"]).to be(true)
      expect(view["capabilities"]["valid"]).to be(true)
      expect(view["routing"]["valid"]).to be(true)
      expect(view["routing"]["routes"].map { |item| item["locale"] })
        .to contain_exactly(*locales)
      expect(view["routing"]["selectors"].map { |item| item["target_path"] })
        .to eq(["/s4-section-100-en.html"])
    end

    it "carries the derived route and view-entry fields" do
      arabic = parsed["routes"].find do |item|
        item["path"] == "/s4-section-100-ar.html"
      end
      expect(arabic).to include(
        "hreflang" => "ar", "html_dir" => "rtl",
        "writing_mode" => "horizontal-tb", "canonical" => false,
      )
      expect(arabic["alternates"].map { |item| item["hreflang"] })
        .to contain_exactly("en", "fr", "es", "ar", "mn", "x-default")
      default = arabic["alternates"].find do |item|
        item["hreflang"] == "x-default"
      end
      expect(default).to include(
        "path" => "/s4-section-100-en.html",
        "href" => "https://example.org/s4-section-100-en.html",
      )
      expect(arabic["variant_route"]).to include(
        "locale" => "ar", "path" => "/s4-section-100-ar.html",
      )

      entry = parsed["view_entries"].find do |item|
        item["id"] == "s4-section-100-ar"
      end
      expect(entry).to include(
        "hreflang" => "ar", "html_dir" => "rtl",
        "writing_mode" => "horizontal-tb",
      )
      expect(entry["alternates"].map { |item| item["hreflang"] })
        .to include("x-default")
      expect(entry["variant_route"]["locale"]).to eq("ar")
    end

    it "emits the symbolic selector redirects into _redirects before the fallback" do
      expect(files["_redirects"]).to include(
        "/s4-section-100-en/latest.html /s4-section-100-en.html 301",
      )
      expect(files["_redirects"].index("/s4-section-100-en/latest.html"))
        .to be < files["_redirects"].index("/* ")
    end

    it "round-trips the locale variant fields through the SiteBundle model" do
      restored = bundle.from_json(files["site-bundle.json"])
      expect(restored.locale_variants.to_hash).to eq(parsed["locale_variants"])
      arabic = restored.routes.find do |item|
        item.path == "/s4-section-100-ar.html"
      end
      expect(arabic.hreflang).to eq("ar")
      expect(arabic.html_dir).to eq("rtl")
      expect(arabic.writing_mode).to eq("horizontal-tb")
      expect(arabic.alternates.map(&:hreflang)).to include("x-default")
      expect(arabic.variant_route.locale).to eq("ar")
      entry = restored.view_entries.find do |item|
        item.id == "s4-section-100-mn"
      end
      expect(entry.writing_mode).to eq("vertical-rl")
      expect(entry.variant_route.locale).to eq("mn")
    end

    it "exposes the locale variant types in the SiteBundle JSON schema" do
      schema = bundle.json_schema
      expect(schema["properties"]).to have_key("locale_variants")
      expect(schema["$defs"].keys).to include(
        "LocaleVariants", "LocaleRoute", "LocaleSelector", "Alternate",
      )
    end

    it "omits the locale variant fields when the model has none" do
      plain_files = site_model::SpaSerializer.new(build_model).emit.files
                              .to_h { |file| [file.path, file.content] }
      plain = JSON.parse(plain_files["site-bundle.json"])
      expect(plain).not_to have_key("locale_variants")
      expect(plain["routes"].first).not_to have_key("hreflang")
      expect(plain["view_entries"].first).not_to have_key("html_dir")
    end
  end
end
