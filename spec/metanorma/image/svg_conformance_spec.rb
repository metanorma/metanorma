# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/image"

RSpec.describe "Metanorma::Image SVG conformance" do
  let(:fixtures) { File.expand_path("../../fixtures", __dir__) }
  let(:malformed) { File.join(fixtures, "invalid_svg_aria_label.svg") }
  let(:profile_path) do
    File.expand_path(
      "../../../lib/metanorma/standoc/svg_conform_profile/metanorma.yml",
      __dir__
    )
  end

  it "reports the illegal XML control character through Claricle" do
    report = Metanorma::Image.svg_conformance_report(malformed)
    expect(report.valid).to eq :no
    codes = report.issues.map(&:code)
    expect(codes).to include("svg.not_well_formed")
  end

  it "repairs the SVG deterministically and removes the control character" do
    result = Metanorma::Image.svg_repair(malformed)
    expect(result.valid).not_to eq "no"
    expect(result.changed).to be true
    expect(result.fixes.map(&:code)).to include("svg.illegal_character_removed")
    expect(result.output).not_to include("\u0001")
    expect { Moxml.parse(result.output) }.not_to raise_error
  end

  it "locates the first illegal XML 1.0 character as a line and column" do
    line, column = Metanorma::Image.svg_illegal_character_position(
      File.binread(malformed)
    )
    expect(line).to eq 4
    expect(column).to eq 19
  end

  it "loads the owned metanorma conform profile and validates SVG content" do
    profile = Metanorma::Image.svg_conform_profile_file(profile_path)
    expect(profile.name).to eq "metanorma"
    svg = File.read(File.join(fixtures, "clip_path_group.svg"))
    result = Metanorma::Image.svg_conform_validate(svg, profile: profile)
    expect(result).to be_valid
  end

  it "reports a missing viewBox through Eikogram conformance" do
    profile = Metanorma::Image.svg_conform_profile_file(profile_path)
    svg = File.read(File.join(fixtures, "missing_viewbox.svg"))
    result = Metanorma::Image.svg_conform_validate(svg, profile: profile)
    expect(result).not_to be_valid
    expect(result.errors.map(&:requirement_id)).to include("viewbox_required")
  end
end
