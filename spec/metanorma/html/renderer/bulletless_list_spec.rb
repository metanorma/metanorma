# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe "HTML renderer bulletless lists" do
  let(:presentation) do
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata type="standard"><title language="en">Bulletless lists</title><language>en</language></bibdata>
        <sections>
          <clause id="A" inline-header="false" obligation="normative">
            <title id="T">Clause</title>
            <fmt-title depth="1">Clause</fmt-title>
            <ul id="U1" type="nobullet">
              <li id="UL1"><fmt-name id="FN1"><semx element="autonum" source="UL1"></semx></fmt-name><p id="P1">No bullets</p></li>
            </ul>
            <ol id="O1" type="no-bullet">
              <li id="OL1"><fmt-name id="FN2"><semx element="autonum" source="OL1"></semx></fmt-name><p id="P2">No numbers</p></li>
            </ol>
            <ul id="U2">
              <li id="UL2"><fmt-name id="FN3"><semx element="autonum" source="UL2">—</semx></fmt-name><p id="P3">Bullets</p></li>
            </ul>
          </clause>
        </sections>
      </metanorma>
    XML
  end

  def generate(xml = presentation)
    document = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
    Metanorma::Html::Generator.generate(document)
  end

  let(:page) { moxml_html(generate) }

  it "suppresses the marker on a bulletless unordered list" do
    ul = page.at_css("#U1")

    expect(ul["class"].to_s.split).to include("nobullet")
    expect(ul.at_css(".li-label")).to be_nil
  end

  it "suppresses the marker on a bulletless ordered list" do
    ol = page.at_css("#O1")

    expect(ol["class"].to_s.split).to include("nobullet")
    expect(ol.at_css(".li-label")).to be_nil
  end

  it "keeps the label of an ordinary unordered list" do
    ul = page.at_css("#U2")

    expect(ul["class"].to_s.split).not_to include("nobullet")
    expect(ul.at_css(".li-label").text.strip).not_to be_empty
  end

  it "ships the bulletless suppression stylesheet rule" do
    expect(generate).to include("ul.nobullet")
  end
end
