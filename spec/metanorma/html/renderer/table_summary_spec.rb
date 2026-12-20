# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A table's summary attribute is its accessible description. The old HTML
# kept it as hidden caption text; the new renderer dropped it.
RSpec.describe "HTML renderer table summary" do
  def table_html(summary)
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    xml = File.read(fixture)
      .sub('<table id="table1"', %(<table id="table1" summary="#{summary}"))
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    Nokogiri::HTML(html).at_css("table#table1")
  end

  it "keeps the summary as a screen-reader caption" do
    caption = table_html("Rows give &lt;grain&gt; types").at_css("caption")
    expect(caption["class"]).to eq("table-summary")
    expect(caption.text).to eq("Rows give <grain> types")
  end

  it "adds no caption when the summary is blank" do
    expect(table_html(" ").at_css("caption")).to be_nil
  end
end
