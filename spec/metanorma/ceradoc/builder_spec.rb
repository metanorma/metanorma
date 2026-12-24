# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "nokogiri"

RSpec.describe Metanorma::Ceradoc::Builder do
  let(:core) { Ceradoc::CoreModel }

  def document(*children)
    core::DocumentElement.new(title: "Example", children: children)
  end

  def xml(model)
    Nokogiri::XML(model.to_xml).remove_namespaces!
  end

  it "builds the Standoc semantic root directly from CoreModel" do
    root = described_class.build(document(core::ParagraphBlock.new(content: "Text")))

    expect(root).to be_a(Metanorma::Standoc::Document::Root)
    expect(root.type).to eq("semantic")
    expect(xml(root).at_xpath("//p").text).to eq("Text")
  end

  it "preserves mixed inline order" do
    children = [
      core::TextContent.new(text: "A "),
      core::BoldElement.new(children: [core::TextContent.new(text: "bold ")]),
      core::TextContent.new(text: " Z"),
    ]
    out = xml(described_class.build(document(core::ParagraphBlock.new(children: children))))
    expect(out.at_xpath("//p").inner_html).to eq("A <strong>bold </strong> Z")
  end

  it "parses AsciiDoc and resolves includes against the source directory" do
    dir = Dir.mktmpdir("ceradoc-include")
    begin
      File.write(File.join(dir, "part.adoc"), "Included paragraph.\n")
      File.write(File.join(dir, "main.adoc"), "= Example\n\n== Scope\n\ninclude::part.adoc[]\n")
      root = described_class.parse(
        File.read(File.join(dir, "main.adoc")),
        base_dir: dir,
        resolve_includes: true,
      )
      expect(xml(root).at_xpath("//p").text).to eq("Included paragraph.")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "fails closed on unsupported CoreModel content" do
    expect do
      described_class.build(document(core::PassBlock.new(content: "<raw/>")))
    end.to raise_error(Metanorma::Ceradoc::UnsupportedNode, /PassBlock/)
  end
end
