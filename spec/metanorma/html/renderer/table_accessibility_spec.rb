# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html"

# Tables carry an accessible name (caption), scoped header cells, and a
# focusable scroll region that is named from the table's own label.
RSpec.describe "HTML renderer table accessibility" do
  def render_html
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <sections>
          <clause id="c"><title>C</title>
            <table id="t1">
              <name>Values</name>
              <fmt-name>Table 1 — Values</fmt-name>
              <thead><tr><th>Head</th></tr></thead>
              <tbody><tr><th>Row</th><td>1</td></tr></tbody>
            </table>
            <table id="t2">
              <thead><tr><th>Col</th></tr></thead>
              <tbody><tr><td>2</td></tr></tbody>
            </table>
            <table id="t3" summary="Summary of the table">
              <tbody><tr><td>3</td></tr></tbody>
            </table>
          </clause>
        </sections>
      </metanorma>
    XML
    doc = Nokogiri::HTML(
      Metanorma::Html::StandardRenderer.new.generate_full_document(root),
    )
    [doc, doc.at_css("table#t1"), doc.at_css("table#t2"), doc.at_css("table#t3")]
  end

  it "makes every scroll wrapper a focusable, named region" do
    doc, = render_html

    wrappers = doc.css(".table-scroll-wrapper")
    expect(wrappers.length).to eq(3)
    wrappers.each do |wrapper|
      expect(wrapper["tabindex"]).to eq("0")
      expect(wrapper["role"]).to eq("region")
      expect(wrapper["aria-label"].to_s.strip).not_to be_empty
    end
  end

  it "labels the scroll region from the table name, else summary, else Table" do
    doc, = render_html

    expect(doc.at_css("table#t1").parent["aria-label"]).to eq("Table 1 — Values")
    expect(doc.at_css("table#t3").parent["aria-label"])
      .to eq("Summary of the table")
    expect(doc.at_css("table#t2").parent["aria-label"]).to eq("Table")
  end

  it "emits a caption for every table" do
    _, t1, t2, t3 = render_html

    aggregate_failures do
      expect(t1.at_css("caption").text).to eq("Table 1 — Values")
      expect(t2.at_css("caption").text).to eq("Table")
      expect(t3.at_css("caption").text).to eq("Summary of the table")
    end
  end

  it "scopes header cells: col in thead, row in tbody" do
    _, t1, t2, = render_html

    aggregate_failures do
      expect(t1.css("thead th").map { |th| th["scope"] }).to eq(["col"])
      expect(t1.css("tbody th").map { |th| th["scope"] }).to eq(["row"])
      expect(t2.css("thead th").map { |th| th["scope"] }).to eq(["col"])
      expect(t2.css("tbody td")[0]["scope"]).to be_nil
    end
  end
end
