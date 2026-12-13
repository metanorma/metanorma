# frozen_string_literal: true

require "spec_helper"

RSpec.describe "deviation mark XML mappings" do
  it "round-trips a changed paragraph with a dotted underline" do
    xml = '<p deviation="changed">a <underline style="dotted">b</underline></p>'
    klass = Metanorma::Document::Components::Paragraphs::ParagraphBlock
    paragraph = klass.from_xml(xml)

    expect(paragraph.deviation).to eq("changed")
    expect(paragraph.underline.first.style).to eq("dotted")

    output = Nokogiri::XML(paragraph.to_xml).root
    expect(output["deviation"]).to eq("changed")
    expect(output.at_xpath("underline")["style"]).to eq("dotted")
    expect(output.text).to eq("a b")

    restored = klass.from_xml(paragraph.to_xml)
    expect(restored.deviation).to eq("changed")
    expect(restored.underline.first.style).to eq("dotted")
  end

  it "round-trips underline type alongside style" do
    klass = Metanorma::Document::Components::TextElements::UnderlineElement
    underline = klass.from_xml('<underline style="dotted" type="single">b</underline>')

    expect(underline.style).to eq("dotted")
    expect(underline.type).to eq("single")

    output = Nokogiri::XML(underline.to_xml).root
    expect(output["style"]).to eq("dotted")
    expect(output["type"]).to eq("single")
    expect(output.text).to eq("b")

    restored = klass.from_xml(underline.to_xml)
    expect(restored.style).to eq("dotted")
    expect(restored.type).to eq("single")
  end

  it "round-trips an added table" do
    klass = Metanorma::Document::Components::Tables::TableBlock
    table = klass.from_xml('<table deviation="added"><tbody><tr><td>a</td></tr></tbody></table>')

    expect(table.deviation).to eq("added")

    output = Nokogiri::XML(table.to_xml).root
    expect(output["deviation"]).to eq("added")
    expect(output.at_xpath("tbody/tr/td").text).to eq("a")
    expect(klass.from_xml(table.to_xml).deviation).to eq("added")
  end

  it "leaves optional marks absent on unmarked content" do
    [Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml("<p>a</p>"),
     Metanorma::Document::Components::Tables::TableBlock.from_xml("<table/>")].each do |block|
      expect(block.deviation).to be_nil
      expect(Nokogiri::XML(block.to_xml).root["deviation"]).to be_nil
    end

    underline = Metanorma::Document::Components::TextElements::UnderlineElement
      .from_xml("<underline>b</underline>")
    expect(underline.style).to be_nil
    expect(underline.type).to be_nil
    output = Nokogiri::XML(underline.to_xml).root
    expect(output["style"]).to be_nil
    expect(output["type"]).to be_nil
  end
end
