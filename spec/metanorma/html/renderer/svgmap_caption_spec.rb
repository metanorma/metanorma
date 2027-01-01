# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/standoc/document"
require "metanorma/html"

# Presentation XML keeps <svgmap> as the source, whose figure has no number,
# and adds the numbered figure after it in <semx element="svgmap">.
RSpec.describe "HTML renderer svgmap figure caption" do
  let(:svg) { '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"/>' }
  let(:presented) do
    <<~XML
      <semx element="svgmap" source="map1">
        <figure id="fig-a"><name id="n2">Pond layout</name>
          <fmt-name><span class="fmt-caption-label">Figure 7</span><span class="fmt-caption-delim"> — </span><semx element="name" source="n2">Pond layout</semx></fmt-name>
          <image id="i2" src="" mimetype="image/svg+xml">#{svg}</image></figure>
      </semx>
    XML
  end

  def root(after_svgmap)
    Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard"><title language="en">Invented</title><language>en</language></bibdata>
        <sections><clause id="c1"><fmt-title>1 Ponds</fmt-title>
          <svgmap id="map1">
            <figure id="source-a"><name id="n1">Pond layout</name><fmt-name><semx element="name" source="n1">Pond layout</semx></fmt-name>
              <image id="i1" src="" mimetype="image/svg+xml">#{svg}</image></figure>
            <target href="1"><link target="https://example.com/pond"/></target>
          </svgmap>
          #{after_svgmap}
        </clause></sections>
      </metanorma>
    XML
  end

  def page(after_svgmap)
    Nokogiri::HTML(Metanorma::Html::StandardRenderer.new
      .generate_full_document(root(after_svgmap)))
  end

  it "shows the numbered figure once, in place of the source figure" do
    figures = page(presented).css("figure")
    expect(figures.map { |f| f["id"] }).to eq(["fig-a"])
    expect(figures.first.at_css("figcaption").text.strip)
      .to eq("Figure 7 — Pond layout")
  end

  it "keeps the source's link targets for the numbered figure" do
    clause = root(presented).sections.clause.first
    svgmaps = []
    Metanorma::Html::StandardRenderer.new.walk_ordered(clause) do |_type, obj|
      svgmaps << obj if obj.respond_to?(:target) && obj.respond_to?(:figure)
    end
    expect(svgmaps.map { |m| [m.figure.map(&:id), m.target.map(&:href)] })
      .to eq([[["fig-a"], ["1"]]])
  end

  it "shows the source figure when there is no presented copy" do
    expect(page("").css("figure").map { |f| f["id"] }).to eq(["source-a"])
  end
end
