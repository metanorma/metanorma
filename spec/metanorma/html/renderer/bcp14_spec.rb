# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# <bcp14> (MUST, SHALL, ...) used to print nothing, so the requirement
# words vanished from paragraphs and table cells.
RSpec.describe "HTML renderer bcp14" do
  def page_for(body)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard"><title language="en">Invented</title></bibdata>
        <sections>
          <clause id="c1" displayorder="1">
            <fmt-title depth="1">Scope</fmt-title>
            #{body}
          </clause>
        </sections>
      </metanorma>
    XML
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Standoc::Document::Root.from_xml(xml),
      ),
    )
  end

  def squish(node)
    node.text.gsub(/\s+/, " ").strip
  end

  it "renders bcp14 in a paragraph as a classed span" do
    page = page_for('<p id="p1">A system <bcp14>MUST</bcp14> comply.</p>')
    expect(page.at_css("#p1 span.bcp14")&.text).to eq("MUST")
    expect(squish(page.at_css("#p1"))).to eq("A system MUST comply.")
  end

  it "renders bcp14 in a table cell" do
    page = page_for(<<~XML)
      <table id="t1"><tbody><tr>
        <td>It <bcp14>SHALL</bcp14> hold</td>
      </tr></tbody></table>
    XML
    expect(page.at_css("#t1 td span.bcp14")&.text).to eq("SHALL")
    expect(squish(page.at_css("#t1 td"))).to eq("It SHALL hold")
  end

  [
    ["emphasis", "<em>", "</em>", "em"],
    ["strong", "<strong>", "</strong>", "strong"],
    ["link", '<link target="http://example.org/">', "</link>", "a"],
  ].each do |name, open, close, tag|
    it "renders bcp14 nested in #{name}, in a paragraph and a cell" do
      page = page_for(<<~XML)
        <p id="p1">x #{open}<bcp14>MUST</bcp14> y#{close} z</p>
        <table id="t1"><tbody><tr>
          <td>x #{open}<bcp14>MUST</bcp14> y#{close} z</td>
        </tr></tbody></table>
      XML
      expect(page.at_css("#p1 #{tag} span.bcp14")&.text).to eq("MUST")
      expect(squish(page.at_css("#p1"))).to eq("x MUST y z")
      expect(page.at_css("#t1 td #{tag} span.bcp14")&.text).to eq("MUST")
      expect(squish(page.at_css("#t1 td"))).to eq("x MUST y z")
    end
  end

  it "renders bcp14 inside a footnote" do
    page = page_for(<<~XML)
      <p id="p1">Text<fn reference="1"><p>It <bcp14>SHOULD</bcp14> be so</p></fn>.</p>
    XML
    expect(page.css("span.bcp14").map(&:text)).to include("SHOULD")
  end
end
