# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "json"
require "tmpdir"

RSpec.describe "SVG source validation (metanorma#2173)" do
  let(:fixtures) { File.expand_path("../fixtures", __dir__) }

  around do |example|
    Dir.mktmpdir("svg-source-validation") do |dir|
      @dir = dir
      example.run
    end
  end

  def copy_fixture(name)
    target = File.join(@dir, name)
    FileUtils.cp(File.join(fixtures, name), target)
    target
  end

  def write_document(name, images)
    path = File.join(@dir, "#{name}.adoc")
    figures = images.each_with_index.map do |image, index|
      "[[fig#{index + 1}]]\n.Figure #{index + 1}\nimage::#{image}[Figure #{index + 1}]\n"
    end.join("\n")
    File.write(path, "= Test Document\n\n== Scope\n\n#{figures}")
    path
  end

  def compile(doc, **options)
    Metanorma::Compile.new.compile(
      doc, type: :generic, extension_keys: [:xml], output_dir: @dir,
           baseassetpath: @dir, no_install_fonts: true,
           agree_to_terms: true, **options
    )
    nil
  rescue SystemExit => e
    e.status
  end

  def diagnostics(name)
    path = File.join(@dir, "#{name}.diagnostics.json")
    return [] unless File.exist?(path)

    JSON.parse(File.read(path)).fetch("diagnostics")
  end

  it "repairs control characters in attributes and text, and compiles cleanly" do
    copy_fixture("invalid_svg_attribute.svg")
    copy_fixture("invalid_svg_text.svg")
    doc = write_document(
      "svg_repaired",
      ["invalid_svg_attribute.svg", "invalid_svg_text.svg"]
    )

    expect(compile(doc)).to be_nil

    list = diagnostics("svg_repaired")
    repairs = list.select { |d| d["rule_id"] == "STANDOC_77" }
    expect(repairs.size).to eq 2
    expect(repairs.map { |d| d.dig("source_span", "file") })
      .to all(end_with(".svg"))
    expect(repairs.map { |d| d["remediation"] })
      .to eq ["svg.illegal_character_removed", "svg.illegal_character_removed"]
    expect(repairs.map { |d| d.dig("source_span", "line") }).to all(eq 4)
    expect(repairs.map { |d| d.dig("source_span", "column") }).to all(be_a(Integer))
    expect(list.none? { |d| d["policy"] == "error" }).to be true

    xml = File.read(File.join(@dir, "svg_repaired.xml"))
    expect(xml).to include("<svg")
    expect(xml).to include("shapebody")
    expect(xml).to include(">AB<")
    expect(xml).not_to include("\u0001")
  end

  it "repairs the aria-label U+0001 pattern and emits structured diagnostics" do
    copy_fixture("invalid_svg_aria_label.svg")
    doc = write_document("svg_aria_label", ["invalid_svg_aria_label.svg"])

    status = compile(doc)
    expect(status).to be_a(Integer).and be_positive

    list = diagnostics("svg_aria_label")
    repair = list.find { |d| d["rule_id"] == "STANDOC_77" }
    expect(repair).not_to be_nil
    expect(repair.dig("source_span", "file"))
      .to end_with("invalid_svg_aria_label.svg")
    expect(repair.dig("source_span", "line")).to eq 4
    expect(repair.dig("source_span", "column")).to eq 19
    expect(repair["remediation"]).to eq "svg.illegal_character_removed"

    # validation diagnosed the remaining profile issue at the source file
    error = list.find do |d|
      d["rule_id"] == "STANDOC_56" && d.dig("source_span", "file")
    end
    expect(error).not_to be_nil
    expect(error["policy"]).to eq "error"
    expect(list.map { |d| d["message"] }.join("\n")).not_to include("Moxml")
  end

  it "reports an unrepairable malformed SVG as a structured error rather than crashing" do
    copy_fixture("malformed_svg_unclosed.svg")
    doc = write_document("svg_malformed", ["malformed_svg_unclosed.svg"])

    status = compile(doc)
    expect(status).to be_a(Integer).and be_positive

    list = diagnostics("svg_malformed")
    error = list.find { |d| d["rule_id"] == "STANDOC_78" }
    expect(error).not_to be_nil
    expect(error["policy"]).to eq "error"
    expect(error.dig("source_span", "file")).to end_with("malformed_svg_unclosed.svg")
    expect(error.dig("source_span", "line")).to be_a(Integer)
    expect(list.map { |d| d["message"] }.join("\n")).not_to include("Moxml")
  end
end
