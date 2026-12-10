# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/html"

# The ISO-style cover reads one title; IEEE and ITU covers carry further
# title lines that their themes now show through a cover partial override.
RSpec.describe "IEEE and ITU cover title lines" do
  def render_cover(titles, theme)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          #{titles}
          <docidentifier>TST 7</docidentifier>
          <docnumber>7</docnumber>
          <language>en</language>
        </bibdata>
        <sections><clause id="c"><title>Scope</title><p>Body.</p></clause></sections>
      </metanorma>
    XML
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    html = Metanorma::Iso::Html::Renderer.new.generate_full_document(
      root, theme: Metanorma::Html::Theme.load(theme)
    )
    Nokogiri::HTML(html).at_css(".title-section")
  end

  it "shows the IEEE full designation line above the short title" do
    cover = render_cover(<<~T, :ieee)
      <title type="main" language="en">Draft Standard for Sample Practice</title>
      <title type="title-main" language="en">Sample Practice</title>
    T
    expect(cover.at_css(".cover-title-full").text)
      .to eq("Draft Standard for Sample Practice")
  end

  it "shows the ITU resolution designation and its place and date" do
    cover = render_cover(<<~T, :itu)
      <title type="main" language="en">Sample rules</title>
      <title type="resolution" language="en">RESOLUTION 1 (Rev. Sample, 2016)</title>
      <title type="resolution-placedate" language="en">Sample, 2016</title>
    T
    expect(cover.at_css(".cover-supertitle").text)
      .to eq("RESOLUTION 1 (Rev. Sample, 2016)")
    expect(cover.at_css(".cover-subtitle").text).to eq("Sample, 2016")
  end

  it "shows the ITU document number before the title" do
    cover = render_cover(<<~T, :itu)
      <title type="main" language="en">Sample guide</title>
    T
    ids = cover.css("p.cover-doc-id").map(&:text)
    expect(ids).to include("7")
  end
end
