# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_model_spec_helper"
require "tmpdir"

RSpec.describe "profile wiring into SiteModel and serializers" do
  let(:collection) { Metanorma::Document::Collection }
  let(:fixture_dir) do
    File.expand_path(
      "../../../fixtures/collection/site_profile", __dir__
    )
  end
  let(:graph) { site_section_graph }
  let(:profile_reference) do
    collection::ProfileReference.new(
      name: "example-site", kind: "site", version: "1",
      source: "local", options: { "file" => "site.yaml" }
    )
  end

  def build_config(outputs: nil, site: nil, profile: profile_reference)
    outputs ||= [
      collection::OutputConfig.new(
        name: "site_spa", kind: "site-spa", view: "clauses",
        layout: "pages", profile: "example-site", destination: "."
      ),
      collection::OutputConfig.new(
        name: "site_static", kind: "site-static", view: "clauses",
        layout: "pages", profile: "example-site", destination: "."
      ),
    ]
    site ||= collection::SiteSettings.new(
      base_url: "https://example.org/docs",
      base_path: "/docs",
    )
    collection::RenderingConfiguration.new(
      collection: "example",
      views: [site_clause_view],
      layouts: [site_layout],
      profiles: [profile],
      outputs: outputs,
      site: site,
    )
  end

  def build_pipeline(config: build_config)
    collection::Pipeline.new(
      configuration: config, graph: graph, root: fixture_dir,
    )
  end

  describe "SiteModel profile data" do
    it "carries resolved profile, theme tokens, metadata and assets" do
      result = build_pipeline.build(output: "site_spa", write: false)
      expect(result).to be_valid

      model = result.model("site_spa")
      expect(model.site_profile).not_to be_nil
      expect(model.site_profile.id).to eq("example")
      expect(model.theme_profile).not_to be_nil
      expect(model.theme_profile.primary).to eq("#112233")

      expect(model.metadata.title).to eq("Example Site")
      expect(model.metadata.description).to eq("Example description.")
      expect(model.metadata.site_name).to eq("Example Site Name")
      expect(model.metadata.language).to eq("en")
      expect(model.metadata.direction).to eq("ltr")
      expect(model.metadata.keywords).to eq(%w[example profile])
      expect(model.metadata.base_url).to eq("https://example.org/docs")

      tokens = model.theme_tokens
      expect(tokens.theme_name).to eq("example")
      expect(tokens.profile_name).to eq("example")
      expect(tokens.default_mode).to eq("light")
      expect(tokens.modes).to eq(%w[light dark])
      expect(tokens.palette.primary).to eq("#112233")
      expect(tokens.typography.font_body).to eq("Example Sans")
      expect(tokens.font_url)
        .to eq("https://fonts.example.test/css2?family=Example+Sans&" \
               "display=swap")
      expect(tokens.stylesheet).to eq("assets/profile/example-theme.css")
      expect(tokens.logo)
        .to eq("assets/profile/assets/example-logo.svg")
      expect(tokens.logo_alt).to eq("Example logo")
      expect(tokens.css_variables).to include(
        "--site-color-primary" => "#112233",
        "--site-color-accent-deep" => "#667788",
        "--site-color-gradient" =>
          "linear-gradient(135deg, #112233 0%, #445566 100%)",
        "--site-font-body" => '"Example Sans", system-ui, sans-serif',
        "--site-font-mono" => '"Example Mono", ui-monospace, monospace',
      )

      expect(model.theme.kind).to eq("theme")
      expect(model.theme.name).to eq("example")
      expect(model.theme.checksum).to match(/\A[0-9a-f]{64}\z/)

      asset_paths = model.assets.map(&:path)
      expect(asset_paths).to include(
        "assets/profile/assets/example-logo.svg",
        "assets/profile/example-theme.css",
      )
      logo_ref = model.assets.find do |asset|
        asset.path == "assets/profile/assets/example-logo.svg"
      end
      expect(logo_ref.kind).to eq("image")
      expect(logo_ref.media_type).to eq("image/svg+xml")
      expect(model.profile_assets.map(&:path)).to include(
        "assets/profile/assets/example-logo.svg",
        "assets/profile/example-theme.css",
      )
    end

    it "lets configuration metadata override profile defaults" do
      site = collection::SiteSettings.new(
        base_url: "https://example.org/docs",
        base_path: "/docs",
        start_route: "clause/clause-1.html",
        metadata: {
          "title" => "Configured Title",
          "description" => "Configured description",
          "site_name" => "Configured Site",
          "language" => "fr",
          "keywords" => %w[configured],
        },
      )
      pipeline = build_pipeline(config: build_config(site: site))
      result = pipeline.build(output: "site_spa", write: false)
      expect(result).to be_valid
      meta = result.model("site_spa").metadata
      expect(meta.title).to eq("Configured Title")
      expect(meta.description).to eq("Configured description")
      expect(meta.site_name).to eq("Configured Site")
      expect(meta.language).to eq("fr")
      expect(meta.keywords).to eq(%w[configured])
      expect(meta.start_route).to eq("/docs/clause/clause-1.html")
    end

    it "reports missing or unsafe profiles before building" do
      missing = build_config(profile: collection::ProfileReference.new(
        name: "missing-site", kind: "site", source: "local",
        options: { "file" => "missing.yaml" }
      ))
      Dir.mktmpdir("profile-missing") do |dir|
        outputs = [
          collection::OutputConfig.new(
            name: "site_spa", kind: "site-spa", view: "clauses",
            layout: "pages", profile: "missing-site", destination: "."
          ),
        ]
        pipeline = build_pipeline(
          config: build_config(outputs: outputs, profile: missing.profiles.first),
        )
        result = pipeline.build(destination_root: dir)
        expect(result).not_to be_valid
        expect(result.error_codes).to include("profile_not_found")
        expect(Dir.children(dir)).to be_empty
      end

      unsafe = collection::ProfileReference.new(
        name: "unsafe-site", kind: "site", source: "local",
        options: { "file" => "../site.yaml" }
      )
      outputs = [
        collection::OutputConfig.new(
          name: "site_spa", kind: "site-spa", view: "clauses",
          layout: "pages", profile: "unsafe-site", destination: "."
        ),
      ]
      pipeline = build_pipeline(
        config: build_config(outputs: outputs, profile: unsafe),
      )
      summary = pipeline.plan(output: "site_spa")
      expect(summary).not_to be_valid
      expect(summary.error_codes).to include("unsafe_profile_path")
    end
  end

  describe "site-static profile output" do
    it "emits theme CSS variables and copies profile assets" do
      Dir.mktmpdir("profile-static") do |dir|
        result = build_pipeline.build(
          output: "site_static", destination_root: dir,
        )
        expect(result).to be_valid
        emit = result.emit_result("site_static")
        expect(emit.paths).to include(
          "assets/site.css",
          "assets/profile/assets/example-logo.svg",
          "assets/profile/example-theme.css",
        )

        css = emit.file("assets/site.css").content
        expect(css).to include(":root {")
        expect(css).to include("--site-color-primary: #112233;")
        expect(css).to include("--site-color-accent-deep: #667788;")
        expect(css).to include(
          '--site-font-body: "Example Sans", system-ui, sans-serif;',
        )
        expect(css).to include("html { color-scheme: light; }")
        expect(css).to include("body { font-family: var(--site-font-body,")
        expect(css).to include(":focus-visible {")
        expect(css).to include("@media (prefers-reduced-motion: reduce)")
        expect(css).not_to include("#3a6e85")
        expect(css).not_to include("Source Sans")

        html = emit.file("clause/clause-1.html").content
        expect(html).to include("Jump to content")
        expect(html).to include(
          '<img class="site-logo" ' \
          'src="/docs/assets/profile/assets/example-logo.svg" ' \
          'alt="Example logo">',
        )
        expect(html).to include("Example Site Name")
        expect(html).to include(
          '<link rel="stylesheet" ' \
          'href="https://fonts.example.test/css2?family=Example+Sans&amp;' \
          'display=swap">',
        )
        expect(html).to include(
          '<link rel="stylesheet" ' \
          'href="/docs/assets/profile/example-theme.css">',
        )
        expect(html).to include(
          '<meta property="og:image" ' \
          'content="/docs/assets/profile/assets/example-logo.svg">',
        )
        expect(html).to include(
          '<meta property="og:type" content="website">',
        )
        expect(html).to include(
          '<meta name="twitter:card" content="summary">',
        )
        expect(emit.file("404.html").content).to include("Missing page")

        logo = emit.file("assets/profile/assets/example-logo.svg")
        expect(logo.content)
          .to eq(File.binread(File.join(fixture_dir,
                                        "assets/example-logo.svg")))
        stylesheet = emit.file("assets/profile/example-theme.css")
        expect(stylesheet.content)
          .to eq(File.read(File.join(fixture_dir, "example-theme.css")))
        expect(File.binread(
                 File.join(dir, "assets/profile/assets/example-logo.svg"),
               )).to eq(logo.content.to_s)
      end
    end
  end

  describe "site-spa profile output" do
    it "carries profile/theme tokens in the bundle and copies assets" do
      Dir.mktmpdir("profile-spa") do |dir|
        result = build_pipeline.build(
          output: "site_spa", destination_root: dir,
        )
        expect(result).to be_valid
        emit = result.emit_result("site_spa")
        expect(emit.paths).to include(
          "assets/theme.css",
          "assets/profile/assets/example-logo.svg",
          "assets/profile/example-theme.css",
        )

        bundle = Metanorma::Document::SiteBundle.from_json(
          emit.file("site-bundle.json").content,
        )
        expect(bundle.site_profile).not_to be_nil
        expect(bundle.site_profile.id).to eq("example")
        expect(bundle.site_profile.labels.skip_to_content)
          .to eq("Jump to content")
        expect(bundle.theme_tokens).not_to be_nil
        expect(bundle.theme_tokens.palette.primary).to eq("#112233")
        expect(bundle.theme_tokens.css_variables["--site-color-primary"])
          .to eq("#112233")
        expect(bundle.theme.name).to eq("example")

        shell = emit.file("index.html").content
        expect(shell).to include(
          '<link rel="stylesheet" ' \
          'href="/docs/assets/theme.css">',
        )
        expect(shell).to include(
          '<link rel="stylesheet" ' \
          'href="/docs/assets/profile/example-theme.css">',
        )
        expect(shell).to include(
          'href="https://fonts.example.test/css2?family=Example+Sans&amp;' \
          'display=swap"',
        )

        theme_css = emit.file("assets/theme.css").content
        expect(theme_css).to include("--site-color-primary: #112233;")
        expect(theme_css).to include(
          '--site-font-body: "Example Sans", system-ui, sans-serif;',
        )
        expect(theme_css).not_to include("#3a6e85")

        asset_paths = bundle.assets.map(&:path)
        expect(asset_paths).to include(
          "assets/theme.css",
          "assets/profile/assets/example-logo.svg",
          "assets/profile/example-theme.css",
        )
        manifest = JSON.parse(emit.file("asset-manifest.json").content)
        expect(manifest["assets"].map { |asset| asset["path"] })
          .to include("assets/profile/assets/example-logo.svg")
        expect(File.file?(File.join(
                            dir, "assets/profile/assets/example-logo.svg"
                          ))).to be(true)
      end
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
