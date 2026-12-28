# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"
require "yaml"

RSpec.describe "ProfileResolver flavor source" do
  let(:collection) { Metanorma::Document::Collection }
  let(:resolver) { collection::ProfileResolver.new }
  let(:dir) { Dir.mktmpdir("flavor-profile") }
  let(:data_dir) { File.join(dir, "data", "iho") }

  before do
    FileUtils.mkdir_p(File.join(data_dir, "assets"))
    File.write(File.join(data_dir, "assets", "iho-logo.svg"), "<svg/>")
    File.write(File.join(data_dir, "theme.yaml"), <<~YAML)
      primary: '#05164D'
      accent: '#00AAA9'
      publishers:
        - IHO
      logos:
        - publisher: IHO
          use: cover
          style: color-light
          file: iho-logo.svg
    YAML
    File.write(File.join(data_dir, "site.yaml"), <<~YAML)
      schema_version: 1
      id: iho
      title: IHO S-4
      brand:
        name: IHO
        logo:
          file: assets/iho-logo.svg
          alt: IHO
      palette:
        primary: '#05164D'
        accent: '#00AAA9'
      theme:
        name: iho
        profile: theme.yaml
    YAML
  end

  after { FileUtils.rm_rf(dir) }

  def reference(kind: "site", options: { "flavor" => "iho" },
                with_data_dir: true)
    options = options.merge("data_dir" => data_dir) if with_data_dir
    collection::ProfileReference.new(
      name: "site-web", kind: kind, version: "1",
      source: "flavor", options: options
    )
  end

  it "resolves a flavor's site profile and its referenced theme profile" do
    resolution = resolver.resolve(reference)

    expect(resolution.valid?).to be true
    expect(resolution.site_profile.id).to eq("iho")
    expect(resolution.site_profile.brand.name).to eq("IHO")
    expect(resolution.site_profile.palette.primary).to eq("#05164D")
    expect(resolution.theme_profile.primary).to eq("#05164D")
    expect(resolution.theme_profile.logos.map(&:file)).to eq(["iho-logo.svg"])
  end

  it "accepts theme logo marks kept in the profile's assets directory" do
    resolution = resolver.resolve(reference)

    expect(resolution.diagnostics.map(&:code))
      .not_to include("missing_profile_reference")
  end

  it "resolves a flavor's pdf profile to its stylesheet file" do
    File.write(File.join(data_dir, "pdf.xsl"), <<~XSL)
      <xsl:stylesheet version="1.0"
        xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>
    XSL
    resolution = resolver.resolve(reference(kind: "pdf"))

    expect(resolution.valid?).to be true
    expect(resolution.pdf_profile.path).to eq(File.join(data_dir, "pdf.xsl"))
  end

  it "requires options.flavor for the flavor source" do
    resolution = resolver.resolve(
      reference(options: {})
    )

    expect(resolution.valid?).to be false
    expect(resolution.diagnostics.map(&:code)).to include("invalid_profile_source")
  end

  it "reports a flavor whose data directory does not exist" do
    resolution = resolver.resolve(
      reference(options: { "flavor" => "nope" }, with_data_dir: false)
    )

    expect(resolution.valid?).to be false
    expect(resolution.diagnostics.map(&:code)).to include("profile_source_not_found")
  end
end
