# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe "HTML bibliography entries without formattedref" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  def entry(identifier, tag: "#{identifier}, ", formatted: "")
    xml = <<~XML
      <bibitem id="reference" type="standard">
        #{"<biblio-tag>#{tag}</biblio-tag>" if tag}
        #{formatted}
        <title type="main">Industrial automation systems and integration</title>
        <docidentifier type="ISO">#{identifier}</docidentifier>
        <date type="published"><on>2024</on></date>
        <contributor><role type="author"/><person>
          <name><completename>Jo Doe</completename></name>
        </person></contributor>
        <contributor><organization><name>ISO</name></organization>
          <role type="publisher"/></contributor>
      </bibitem>
    XML
    item = Metanorma::Document::Components::BibData::BibliographicItem.from_xml(xml)
    Nokogiri::HTML.fragment(renderer.render_bibitem(item, 1)).at_css("p")
  end

  ["[1]", "[1]<tab/>"].each do |tag|
    it "retains bibliography metadata after an ordinal tag #{tag}" do
      paragraph = entry("ISO 10303-1:2024", tag: tag)
      expect(paragraph.at_css(".biblio-ordinal").text).to eq("[1]")
      expect(paragraph.text).to include("Jo Doe", "2024",
                                        "Industrial automation systems and integration")
      expect(paragraph.at_css(".ref-publisher").text).to include("ISO")
    end
  end

  ["ISO 10303-1:2024", "ISO 10303-11:2004"].each do |identifier|
    it "renders only the presentation tag for #{identifier}" do
      expect(entry(identifier).text.tr("\u00a0", " ").strip)
        .to eq("#{identifier},")
    end
  end

  it "retains formatted reference content following the tag" do
    paragraph = entry("ISO 10303-1:2024",
                      formatted: "<formattedref><em>Overview</em></formattedref>")
    expect(paragraph.text.tr("\u00a0", " ").gsub(/\s+/, " ").strip)
      .to eq("ISO 10303-1:2024, Overview")
    expect(paragraph.at_css("em").text).to eq("Overview")
  end

  it "retains the metadata fallback when no presentation tag exists" do
    paragraph = entry("ISO 10303-1:2024", tag: false)
    expect(paragraph.text).to include("Industrial automation systems and integration")
    expect(paragraph.at_css(".ref-publisher").text).to include("ISO")
  end
end
