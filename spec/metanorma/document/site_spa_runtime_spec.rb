# frozen_string_literal: true

require_relative "../../support/site_model_spec_helper"
require "tmpdir"

RSpec.describe "site-spa checked-in runtime integration" do
  let(:model) { build_site_model }
  let(:result) { Metanorma::Document::SiteModel::SpaSerializer.new(model).emit }

  # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
  it "emits the checked-in Vue runtime by default without a frontend build" do
    expect(result).to be_valid
    expect(result.error_codes).to be_empty
    runtime = Metanorma::Document::SiteModel::SiteRuntime
    index = result.file("index.html").content

    expect(index).to include('src="/docs/assets/app.iife.js" defer')
    expect(index).to include('href="/docs/assets/app.css"')
    expect(index).to include('data-contract-version="1.0"')
    expect(index).to include('data-schema-version="1.0"')
    expect(index).to include("metanorma-site-theme")
    expect(index).to include('href="#main-content"')
    expect(index).to include('<div id="metanorma-app"')
    expect(index).not_to include('id="metanorma-app" role="main"')
    expect(index).to include('id="route-announcer" class="sr-only"')

    script = result.file("assets/app.iife.js").content
    stylesheet = result.file("assets/app.css").content
    expect(script)
      .to eq(File.binread(File.join(runtime.directory, "app.iife.js")))
    expect(stylesheet)
      .to eq(File.binread(File.join(runtime.directory, "app.css")))
    expect(script).to include("metanorma-site-runtime")
    expect(script).not_to include("SUPPORTED_SCHEMA")
    expect(stylesheet).to include("--site-accent")
    expect(stylesheet).to include(".entry-content")

    script_ref = result.bundle.assets.find do |asset|
      asset.path == "assets/app.iife.js"
    end
    expect(script_ref).not_to be_nil
    expect(script_ref.kind).to eq("script")
    expect(script_ref.size).to eq(script.bytesize)
    expect(script_ref.checksum)
      .to eq(Metanorma::Document::SiteModel::RenderHelpers.checksum(script))
    manifest = JSON.parse(result.file("asset-manifest.json").content)
    manifest_paths = manifest["assets"].map { |asset| asset["path"] }
    expect(manifest_paths).to include(
      "assets/app.iife.js", "assets/app.css",
      "data/docs-clause-clause-1-html.json"
    )
  end

  it "keeps the minimal fallback when an explicit dist is unavailable" do
    Dir.mktmpdir("empty-site-dist") do |dir|
      fallback = Metanorma::Document::SiteModel::SpaSerializer.new(
        model, frontend_dist: dir
      ).emit
      expect(fallback).to be_valid
      expect(fallback.file("assets/app.iife.js").content)
        .to include("SUPPORTED_SCHEMA")
      expect(fallback.file("assets/app.css").content).to include(".site-entry")
      expect(fallback.file("assets/app.iife.js").content)
        .not_to include("metanorma-site-runtime")
    end
  end
end
