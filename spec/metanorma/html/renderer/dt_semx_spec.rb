# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A definition term that is a cross-reference keeps its rendered text in
# <semx element="xref"><fmt-xref>; the term used to render empty.
RSpec.describe "HTML renderer definition term with semx content" do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard"><title language="en">Invented</title></bibdata>
        <sections>
          <clause id="c1" displayorder="1">
            <fmt-title depth="1">Map</fmt-title>
            <dl id="dl1">
              <dt><xref target="c2" style="short" id="x1"/><semx element="xref" source="x1"><fmt-xref target="c2" style="short">Paragraph 2</fmt-xref></semx> to <xref target="c3" style="short" id="x2"/><semx element="xref" source="x2"><fmt-xref target="c3" style="short">Paragraph 3</fmt-xref></semx></dt>
              <dd><p>Invented requirements</p></dd>
            </dl>
          </clause>
          <clause id="c2" displayorder="2"><fmt-title depth="1">Two</fmt-title></clause>
          <clause id="c3" displayorder="3"><fmt-title depth="1">Three</fmt-title></clause>
        </sections>
      </metanorma>
    XML
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Standoc::Document::Root.from_xml(xml),
      ),
    )
  end

  it "shows the cross-reference text in the term" do
    dt = page.at_css("#dl1 dt") || page.css("dt").first
    expect(dt.text.gsub(/\s+/, " ").strip)
      .to eq("Paragraph 2 to Paragraph 3")
  end

  it "links the term to its target" do
    expect(page.css("dt a").map { |a| a["href"] }).to eq(["#c2", "#c3"])
  end
end
