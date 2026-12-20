# frozen_string_literal: true

require_relative "../../support/site_model_spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe Metanorma::Document::SiteModel::SpaSerializer do
  let(:model) { build_site_model }
  let(:serializer) { described_class.new(model) }
  let(:result) { serializer.emit }

  it "declares the site-spa artifact kind" do
    expect(described_class::KIND).to eq("site-spa")
  end

  describe "static site bundle" do
    it "emits the SiteBundle JSON, shell, chunks, manifest and metadata" do
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      expect(result.paths).to include(
        "site-bundle.json", "index.html", "404.html", "sitemap.xml",
        "robots.txt", "asset-manifest.json",
        "data/docs-clause-clause-1-html.json",
        "data/docs-clause-clause-2-html.json",
        "data/docs-clause-clause-3-html.json"
      )
      expect(result.html_files.map(&:path))
        .to contain_exactly("index.html", "404.html")
    end

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "builds a SiteBundle from the same routes, entries and navigation" do
      bundle = result.bundle

      expect(bundle).to be_a(Metanorma::Document::SiteBundle)
      expect(bundle.schema_version).to eq("1.0")
      expect(bundle.contract_version).to eq("1.0")
      expect(bundle.metadata.title).to eq("PDFA Site")
      expect(bundle.metadata.start_route).to eq("/docs/clause/clause-1.html")
      expect(bundle.metadata.base_url).to eq("https://example.org/docs")
      expect(bundle.metadata.keywords).to eq(%w[PDF PDFA])

      expect(bundle.routes.map(&:path)).to eq(model.routes.map(&:path))
      expect(bundle.routes.map(&:entry_id))
        .to eq(model.routes.map(&:primary_entry_id))
      expect(bundle.routes.map(&:data_chunk))
        .to eq(model.routes.map(&:data_chunk))
      expect(bundle.routes.first.aliases).to eq(["/docs/old.html"])
      expect(bundle.routes.first.canonical).to be(true)

      expect(bundle.view_entries.map(&:id))
        .to eq(model.view_entries.map(&:id))
      expect(bundle.view_entries.map(&:route))
        .to eq(model.view_entries.map(&:route))
      expect(bundle.view_entries.first.ancestors)
        .to eq(%w[pub ed-1 part-a section-1])
      expect(bundle.view_entries.first.parent_id).to eq("section-1")

      expect(bundle.navigation.map(&:id)).to eq(["clauses"])
      expect(bundle.variants.map(&:name)).to eq(%w[edition locale])
      expect(bundle.search.documents.map(&:id))
        .to eq(%w[clause-1 clause-2 clause-3])
      expect(bundle.redirects.map(&:from)).to eq(["/docs/old.html"])

      asset_paths = bundle.assets.map(&:path)
      expect(asset_paths).to include(
        "assets/app.iife.js", "assets/app.css",
        "data/docs-clause-clause-1-html.json"
      )
      data_asset = bundle.assets.find do |asset|
        asset.path == "data/docs-clause-clause-1-html.json"
      end
      expect(data_asset.kind).to eq("data")
      expect(data_asset.checksum).not_to be_empty
    end

    it "serializes the bundle through the existing SiteBundle schema" do
      bundle = result.bundle
      json = bundle.to_json
      from_file = JSON.parse(result.file("site-bundle.json").content)

      expect(from_file).to eq(JSON.parse(json))
      expect(from_file["schema_version"]).to eq("1.0")
      expect(from_file["contract_version"]).to eq("1.0")
      expect(from_file["routes"].map { |route| route["path"] })
        .to eq(model.routes.map(&:path))

      parsed = Metanorma::Document::SiteBundle.from_json(json)
      expect(parsed.to_json).to eq(json)
      expect(parsed.compatibility_report).to be_compatible
      expect(parsed.compatibility_report.diagnostics).to be_empty
      expect(parsed.view_entries.first.title).to eq("Purpose")
    end

    it "emits one lazy data chunk per route with entries and links" do
      route = model.routes.first
      chunk_file = result.file(route.data_chunk)
      expect(chunk_file).not_to be_nil
      expect(chunk_file.media_type).to eq("application/json")

      chunk = Metanorma::Document::SiteModel::RouteChunk.from_json(
        chunk_file.content,
      )
      expect(chunk.route.path).to eq(route.path)
      expect(chunk.entries.map(&:id)).to eq(["clause-1"])
      expect(chunk.entries.first.title).to eq("Purpose")
      expect(chunk.entries.first.links.map do |link|
        [link.type, link.target, link.route]
      end).to eq([["xref", "clause-2", "/docs/clause/clause-2.html"]])
      expect(chunk.entries.first.description).to eq("The purpose of the demo.")
    end

    it "emits an app shell that references the bundle and static assets" do
      shell = result.file("index.html").content
      expect(shell).to include("<!DOCTYPE html>")
      expect(shell).to include('<div id="metanorma-app"')
      expect(shell).to include('data-bundle="/docs/site-bundle.json"')
      expect(shell).to include('data-start-route="/docs/clause/clause-1.html"')
      expect(shell).to include('href="/docs/assets/app.css"')
      expect(shell).to include('src="/docs/assets/app.iife.js" defer')
      expect(shell).to include('lang="en"')
      expect(shell).to include("<title>PDFA Site</title>")
      expect(shell).to include("<noscript>")
      expect(result.file("404.html").content).to eq(shell)
    end

    it "emits and links the shared engine component stylesheet" do
      css = result.file("assets/engine.css")
      expect(css).not_to be_nil
      expect(css.media_type).to eq("text/css")
      expect(css.content).to include(".table-scroll-wrapper")
      expect(css.content).to include("--mn-primary:")
      shell = result.file("index.html").content
      expect(shell).to include('href="/docs/assets/engine.css"')
      expect(shell).to include("viewport-fit=cover")
    end

    it "emits the asset manifest, sitemap and robots files" do
      manifest = JSON.parse(result.file("asset-manifest.json").content)
      paths = manifest["assets"].map { |asset| asset["path"] }
      expect(paths).to include("assets/app.iife.js",
                               "data/docs-clause-clause-1-html.json")
      chunk_ref = manifest["assets"].find do |asset|
        asset["path"] == "data/docs-clause-clause-1-html.json"
      end
      expect(chunk_ref["kind"]).to eq("data")
      expect(chunk_ref["checksum"]).to match(/\A[0-9a-f]{64}\z/)

      sitemap = result.file("sitemap.xml").content
      expect(sitemap).to include(
        "<loc>https://example.org/docs/clause/clause-1.html</loc>",
      )
      expect(result.file("robots.txt").content)
        .to include("Sitemap: https://example.org/docs/sitemap.xml")
    end
  end

  describe "static assets" do
    it "copies the built frontend assets when a dist directory exists" do
      Dir.mktmpdir("spa-dist") do |dir|
        File.write(File.join(dir, "app.iife.js"), "console.log('spa');\n")
        File.write(File.join(dir, "app.css"), "body { margin: 0; }\n")
        File.write(File.join(dir, "index.html"), "should not be copied\n")

        built = described_class.new(model, frontend_dist: dir).emit
        expect(built).to be_valid
        expect(built.file("assets/app.iife.js").content)
          .to eq("console.log('spa');\n")
        expect(built.file("assets/app.css").content)
          .to eq("body { margin: 0; }\n")
        expect(built.paths).not_to include("assets/index.html")

        ref = built.bundle.assets.find do |asset|
          asset.path == "assets/app.iife.js"
        end
        expect(ref.kind).to eq("script")
        expect(ref.checksum)
          .to eq(Metanorma::Document::SiteModel::RenderHelpers.checksum(
                   "console.log('spa');\n",
                 ))
        expect(built.file("index.html").content)
          .to include('src="/docs/assets/app.iife.js" defer')
      end
    end

    it "emits caller-supplied asset files and lists them in the manifest" do
      serializer = described_class.new(
        model,
        asset_files: { "assets/logo.svg" => "<svg></svg>\n" },
      )
      built = serializer.emit

      expect(built).to be_valid
      expect(built.file("assets/logo.svg").content).to eq("<svg></svg>\n")
      ref = built.bundle.assets.find { |asset| asset.path == "assets/logo.svg" }
      expect(ref.kind).to eq("image")
      manifest = JSON.parse(built.file("asset-manifest.json").content)
      expect(manifest["assets"].map { |asset| asset["path"] })
        .to include("assets/logo.svg")
    end
  end

  describe "contract version compatibility" do
    it "rejects a newer contract major version with diagnostics" do
      incompatible = Metanorma::Document::SiteModel.from_json(model.to_json)
      incompatible.contract_version = "2.0"
      bad = described_class.new(incompatible).emit

      expect(bad).not_to be_valid
      expect(bad.files).to be_empty
      diagnostic = bad.diagnostics.find do |finding|
        finding.code == "contract_version_incompatible"
      end
      expect(diagnostic).not_to be_nil
      expect(diagnostic.details["field"]).to eq("contract_version")
      expect(diagnostic.details["expected"]).to eq("1.0")
      expect(diagnostic.details["actual"]).to eq("2.0")
    end

    it "accepts an older bundle minor version on a newer runtime" do
      newer_runtime = described_class.new(
        model,
        runtime_contract_version: "1.1",
        runtime_schema_version: "1.1",
      )
      expect(newer_runtime.emit).to be_valid
    end

    it "does not emit partial files when the site model has errors" do
      only_first = Metanorma::Document::Collection::View.new(
        name: "one",
        query: Metanorma::Document::Collection::NodeQuery.new(
          ids: ["clause-1"],
        ),
      )
      broken = build_site_model(view: only_first)
      bad = described_class.new(broken).emit

      expect(bad).not_to be_valid
      expect(bad.files).to be_empty
      expect(bad.error_codes).to include("unresolved_internal_link")
    end
  end

  describe "writing to a destination" do
    it "writes emitted files below the consumer destination" do
      Dir.mktmpdir("spa-out") do |dir|
        written = serializer.write(dir)
        expect(written).to be_valid
        expect(File.file?(File.join(dir, "site-bundle.json"))).to be(true)
        expect(File.read(File.join(dir, "index.html")))
          .to eq(written.file("index.html").content)
        expect(File.file?(File.join(
                            dir, "data/docs-clause-clause-1-html.json"
                          ))).to be(true)
      end
    end

    it "refuses emitted paths that escape the destination" do
      escaping = Metanorma::Document::SiteModel::EmittedFile.new(
        path: "../escape.txt", content: "nope", media_type: "text/plain",
      )
      Dir.mktmpdir("spa-safe") do |dir|
        expect do
          Metanorma::Document::SiteModel::FileWriter.write([escaping], dir)
        end.to raise_error(ArgumentError, /unsafe emitted path/)
      end
    end
  end
end
