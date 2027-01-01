# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Cover document type and dates" do
  def bibdata(inner)
    Metanorma::Standoc::Document::Metadata::StandardBibData.from_xml(<<~XML)
      <bibdata type="standard">#{inner}</bibdata>
    XML
  end

  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "reads the document type of a model that keeps it as an element" do
    element = Struct.new(:language, :value)
    ext = Struct.new(:doctype, :doctype_element)
      .new(nil, [element.new(nil, ["best-practice"])])
    model = Struct.new(:doctype, :ext).new(nil, ext)

    expect(renderer.cover_doctype_label(model)).to end_with("Best Practice")
  end

  it "names a hyphenated stage in words" do
    html = renderer.cover_stage_html(
      bibdata("<status><stage>final-draft</stage></status>"),
    )

    expect(Nokogiri::HTML.fragment(html).at_css(".coverpage-maturity").text)
      .to eq("Final Draft")
  end

  it "shows a midnight timestamp as a date and keeps any other time" do
    dates = "<date type='published'><on>2018-10-31T00:00:00Z</on></date>" \
            "<date type='updated'><on>2018-11-01T09:30:00Z</on></date>"
    page = Nokogiri::HTML.fragment(renderer.cover_dates_html(bibdata(dates)))

    expect(page.css(".coverpage-date").map(&:text))
      .to eq(["Published: 2018-10-31", "Updated: 2018-11-01T09:30:00Z"])
  end
end
