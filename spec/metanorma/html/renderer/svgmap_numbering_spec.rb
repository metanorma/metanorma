# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# ISO parses a clause's <semx> as its own class, so the numbering profile
# counted a <svgmap> figure twice: at its source and at its presented copy.
RSpec.describe "HTML renderer figure numbers around an svgmap" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  def figure(id, number, image_id)
    <<~XML
      <figure id="#{id}" autonum="#{number}"><name id="n#{id}">Pond</name>
        <fmt-name><span class="fmt-caption-label">Figure <semx element="autonum" source="#{id}">#{number}</semx></span><span class="fmt-caption-delim"> — </span><semx element="name" source="n#{id}">Pond</semx></fmt-name>
        <image id="#{image_id}" src="pond.png" mimetype="image/png"/></figure>
    XML
  end

  def reference(target, number)
    "<xref target='#{target}' id='x#{number}'/><semx element='xref' " \
    "source='x#{number}'><fmt-xref target='#{target}'>Figure " \
    "<semx element='autonum' source='#{target}'>#{number}</semx>" \
    "</fmt-xref></semx>"
  end

  let(:page) do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso" type="presentation" flavor="iso">
        <bibdata type="standard"><title language="en">Invented</title><language>en</language></bibdata>
        <sections><clause id="c1" displayorder="1"><fmt-title>1 Ponds</fmt-title>
          <p id="p1">#{reference('mapped', 1)} and #{reference('plain', 2)}</p>
          <svgmap id="map1"><figure id="source" anchor="mapped"><name id="ns">Pond</name>
            <image id="is" src="pond.png" mimetype="image/png"/></figure></svgmap>
          <semx element="svgmap" source="map1">#{figure('mapped', 1, 'i1')}</semx>
          #{figure('plain', 2, 'i2')}
        </clause></sections>
      </metanorma>
    XML
    Nokogiri::HTML(Metanorma::Html::Generator.generate(
                     Metanorma::Iso::Document::Root.from_xml(xml),
                   ))
  end

  it "numbers the two captions 1 and 2" do
    captions = page.css("figcaption").map { |c| c.text.split("—").first.strip }
    expect(captions).to eq(["Figure 1", "Figure 2"])
  end

  it "numbers each reference as its figure" do
    links = page.css("#p1 a").map { |a| [a["href"], a.text.strip] }
    expect(links).to eq([["#mapped", "Figure 1"], ["#plain", "Figure 2"]])
  end
end
