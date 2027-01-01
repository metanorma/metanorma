# frozen_string_literal: true

require "spec_helper"
require "metanorma-standoc"
require "metanorma/standoc/document"
require "metanorma/html"
require "moxml"

RSpec.describe "document HTML shell" do
  let(:html) do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard"><title language="en">Shell candidate</title><docidentifier>TEST 1</docidentifier><language>en</language><script>Latn</script></bibdata>
        <sections><clause id="scope"><fmt-title>1 Scope</fmt-title><p id="sample">Shell sentinel</p></clause></sections>
      </metanorma>
    XML
    converter = Metanorma::Core::Isodoc.create(:standoc, presxml: false,
      html_engine: :document, lang: "en", script: "Latn")
    converter.convert("unused.presentation.xml", xml, true)
  end

  let(:doc) { Moxml.new.parse_html(html) }

  it "renders one main landmark (no nested main.main-section)" do
    expect(doc.css("main").size).to eq(1)
    expect(doc.css("main.main-section").size).to eq(0)
    expect(doc.at_css(".main-section")).not_to be_nil
  end

  it "does not put the navigation role on the toc aside" do
    expect(doc.at_css("#toc-sidebar")["role"]).to be_nil
  end

  it "keeps the skip link inside the header banner" do
    expect(doc.at_css(".doc-header > a.skip-nav")).not_to be_nil
    expect(doc.css("body > a.skip-nav").size).to eq(0)
  end

  it "includes the section component's annex title rule" do
    styles = doc.css("style").map(&:text).join("\n")
    expect(styles).to match(/^\s*\.annex-title\s*\{/)
  end

  it "emits the reader label map for the JS components" do
    labels = doc.at_css("script").text
    expect(labels).to include("window.MN_LABELS")
    expect(labels).to include("search_document")
  end

  it "emits the bilingual reader bar labels in the label map" do
    labels = doc.at_css("script").text
    expect(labels).to include("bilingual_bar_title")
    expect(labels).to include("bilingual_view_both")
    expect(labels).to include("bilingual_colhead_zh")
  end

  it "localizes the header controls from the i18n table" do
    expect(doc.at_css("#search-trigger")["aria-label"]).to eq("Search document")
  end

  it "compiles the scrollable-region focus component and its labels" do
    scripts = doc.css("script").map(&:text).join("\n")
    expect(scripts).to include("data-sc-focus")
    expect(doc.at_css("script").text).to include("scrollable_table")
  end
end
