# frozen_string_literal: true

require "spec_helper"

# A <key> inside a subfigure was typed as a String, so its <dl> (the
# figure-key definitions) was lost on parse.
RSpec.describe Metanorma::Document::Components::AncillaryBlocks::Subfigure do
  let(:subfigure) do
    described_class.from_xml(<<~XML)
      <figure id="f1-a"><name>Part A</name>
      <key><name>Key</name><dl><dt>A</dt><dd><p>area of the plate</p></dd></dl></key>
      </figure>
    XML
  end

  let(:figure) do
    Metanorma::Document::Components::AncillaryBlocks::FigureBlock.from_xml(<<~XML)
      <figure id="f1"><name>Figure</name>
      <figure id="f1-a"><key><dl><dt>B</dt><dd><p>breadth</p></dd></dl></key></figure>
      </figure>
    XML
  end

  it "parses the key as a KeyElement" do
    expect(subfigure.key)
      .to be_a(Metanorma::Document::Components::AncillaryBlocks::KeyElement)
  end

  it "keeps the key's name" do
    expect(subfigure.key.name).not_to be_nil
  end

  it "keeps the key's definition list" do
    expect(subfigure.key.dl)
      .to be_a(Metanorma::Document::Components::Lists::DefinitionList)
  end

  it "writes the key's definitions back on to_xml" do
    expect(subfigure.to_xml).to match(%r{<key>.*<dt>A</dt>.*area of the plate}m)
  end

  it "keeps the definitions through a round trip" do
    again = described_class.from_xml(subfigure.to_xml)

    expect(again.key.dl.to_xml).to include("area of the plate")
  end

  it "reads the key of a subfigure inside a figure" do
    expect(figure.figure.first.key.dl.to_xml).to include("breadth")
  end
end
