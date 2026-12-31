# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/document"
require "metanorma/html"

# The isodoc titlepage listed the bibdata keywords as "Descriptors:".
RSpec.describe "HTML standard cover descriptors" do
  def descriptors(keywords)
    bibdata = Metanorma::Document::Components::BibData::BibData.from_xml(
      "<bibdata><language>en</language>#{keywords}</bibdata>",
    )
    html = Metanorma::Html::StandardRenderer.new
      .render_liquid("_standard_cover.html.liquid", { "cover" => bibdata })
    Nokogiri::HTML.fragment(html).at_css(".cover-descriptors")&.text&.strip
  end

  it "lists vocabulary, taxon and plain keywords in document order" do
    keywords = "<keyword><vocab>ponds</vocab></keyword>" \
               "<keyword><taxon>water</taxon>" \
               "<taxon>lily &amp; reed</taxon></keyword>" \
               "<keyword>frogs</keyword>"
    expect(descriptors(keywords))
      .to eq("Descriptors: ponds, water, lily & reed, frogs")
  end

  it "shows no line without keywords" do
    expect(descriptors("")).to be_nil
  end
end
