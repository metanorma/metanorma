# frozen_string_literal: true

require_relative "../../support/site_model_spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Document::SiteModel::SiteRuntime do
  let(:runtime) { described_class }
  let(:render_helpers) { Metanorma::Document::SiteModel::RenderHelpers }

  it "ships a checked-in runtime manifest with script and stylesheet" do
    manifest = runtime.manifest

    expect(manifest).not_to be_nil
    expect(manifest.schema_version)
      .to eq(Metanorma::Document::SiteBundle::SCHEMA_VERSION)
    expect(manifest.contract_version)
      .to eq(Metanorma::Document::SiteBundle::CONTRACT_VERSION)
    expect(manifest.entry).to eq("app.iife.js")
    expect(manifest.stylesheet).to eq("app.css")
    expect(manifest.assets.map(&:path))
      .to contain_exactly("app.iife.js", "app.css")

    manifest.assets.each do |asset|
      path = File.join(runtime.directory, asset.path)
      content = File.binread(path)
      expect(content.bytesize).to eq(asset.size)
      expect(render_helpers.checksum(content)).to eq(asset.checksum)
    end
  end

  it "loads the checked-in runtime as emitted site assets" do
    files = runtime.files
    expect(files.map(&:path))
      .to contain_exactly("assets/app.iife.js", "assets/app.css")
    script = files.find { |file| file.path == "assets/app.iife.js" }
    stylesheet = files.find { |file| file.path == "assets/app.css" }

    expect(script.media_type).to eq("text/javascript")
    expect(stylesheet.media_type).to eq("text/css")
    expect(script.content).to include("metanorma-site-runtime")
    expect(script.content).to include("metanorma-site-theme")
    expect(stylesheet.content).to include("--site-accent")
    expect(stylesheet.content).to include(".entry-content")
  end

  it "matches the supported contract versions in the runtime source" do
    source = File.read(
      File.expand_path("../../../frontend/src/site/utils/compat.ts", __dir__),
    )
    schema = Metanorma::Document::SiteBundle::SCHEMA_VERSION
    contract = Metanorma::Document::SiteBundle::CONTRACT_VERSION
    expect(source)
      .to include("export const SUPPORTED_SCHEMA_VERSION = '#{schema}'")
    expect(source)
      .to include("export const SUPPORTED_CONTRACT_VERSION = '#{contract}'")
  end

  it "treats missing or unreadable runtime directories as unavailable" do
    Dir.mktmpdir("site-runtime-missing") do |dir|
      expect(runtime.manifest(File.join(dir, "missing"))).to be_nil
      expect(runtime.files(File.join(dir, "missing"))).to eq([])
      expect(runtime.compatible?(nil)).to be(false)
    end
  end
end
