# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# An inline <image> written straight into a <td> or <th> was dropped at
# parse: "('cable' in NX and in CATIA)" lost both screenshots.
RSpec.describe "Table cell inline elements" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  def document(table)
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    xml = File.read(fixture).sub(%r{<table\b.*?</table>}m, table)
    Metanorma::Iso::Document::Root.from_xml(xml)
  end

  def rendered(table)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(document(table)))
      .at_css("#cells")
  end

  let(:images) do
    <<~XML.tr("\n", " ")
      <table id="cells"><thead><tr><th>Head <image id="i1" src="a.png"
      mimetype="image/png" alt="one"/> end</th></tr></thead><tbody><tr><td>('cable'
      <image id="i2" src="b.png" mimetype="image/png" alt="two"/> in NX and
      <image id="i3" src="c.png" mimetype="image/png" alt="three"/> in CATIA)</td>
      </tr></tbody></table>
    XML
  end

  # Text runs and image sources in document order, at any depth: the
  # cell may wrap its inline content in a <p>.
  def outline(node)
    node.xpath(".//text() | .//img").map do |child|
      child.name == "img" ? child["src"] : child.text.split.join(" ")
    end.reject(&:empty?)
  end

  it "renders each image once, in its place in the cell" do
    table = rendered(images)

    expect(outline(table.at_css("th"))).to eq(["Head", "a.png", "end"])
    expect(outline(table.at_css("td")))
      .to eq(["('cable'", "b.png", "in NX and", "c.png", "in CATIA)"])
    expect(table.css("img").size).to eq(3)
  end

  it "keeps the images through to_xml" do
    td = Metanorma::Document::Components::Tables::TextTableCell
    xml = "<td>('cable' <image id=\"i2\" src=\"b.png\" mimetype=\"image/png\"/> " \
          "in NX and <image id=\"i3\" src=\"c.png\" mimetype=\"image/png\"/> in CATIA)</td>"
    cell = td.from_xml(td.from_xml(xml).to_xml)

    parts = []
    cell.each_mixed_content do |child|
      parts << (child.is_a?(String) ? child.strip : child.source)
    end
    expect(parts.reject(&:empty?))
      .to eq(["('cable'", "b.png", "in NX and", "c.png", "in CATIA)"])
  end

  it "prints a concept, a date and an index term once or not at all" do
    cell = <<~XML.tr("\n", " ")
      <table id="cells"><tbody><tr><td>Ask the <concept id="c1"><refterm>auditor</refterm>
      <renderterm>auditor</renderterm></concept><fmt-concept><semx element="concept"
      source="c1"><em>auditor</em></semx></fmt-concept> on <date format="%Y"
      value="2026-01-01" id="d1"/><fmt-date><semx element="date" source="d1">2026</semx></fmt-date><index><primary>audit</primary></index>.</td></tr></tbody></table>
    XML

    expect(rendered(cell).at_css("td").text.split.join(" "))
      .to eq("Ask the auditor on 2026.")
  end

  it "keeps inserted words" do
    cell = '<table id="cells"><tbody><tr><td>It must be ' \
           "<add>very </add>clean</td></tr></tbody></table>"

    expect(rendered(cell).at_css("td").text.split.join(" "))
      .to eq("It must be very clean")
  end
end
