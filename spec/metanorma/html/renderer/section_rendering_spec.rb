# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe "Section rendering consolidation" do
  let(:xml_path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) { File.read(xml_path) }
  let(:doc) { Metanorma::Iso::Document::Root.from_xml(xml) }
  let(:html) { Metanorma::Html::Generator.generate(doc) }
  let(:page) { Nokogiri::HTML(html) }

  it "renders clause sections with correct nesting" do
    clauses = page.css("main > div > div, main > div > div > div")
    expect(clauses.length).to be > 0
  end

  it "renders section titles as heading elements" do
    headings = page.css("main h1, main h2, main h3")
    expect(headings.length).to be > 0
  end

  it "renders foreword section with foreword-title class" do
    expect(page.at_css(".foreword-title")).not_to be_nil
  end

  it "renders abstract or intro sections with intro-title class when present" do
    intro = page.at_css(".intro-title")
    # The fixture may or may not have an abstract/intro
    expect(intro.text).not_to be_empty if intro
  end

  it "renders annex sections" do
    annexes = page.css(".section-sub[id]")
    expect(annexes.length).to be > 0
  end

  it "renders terms section with term entries" do
    terms = page.css(".term-name, .TermNum")
    expect(terms.length).to be > 0
  end

  # spec_helper parses with Nokogiri, which hands back an Array even for a
  # single-valued attribute. Applications parse with lutaml's Moxml default,
  # where a single-valued terms attribute keeps only the first clause and the
  # document walk repeats it once per sibling.
  it "renders each of several sibling terms clauses once" do
    previous = Lutaml::Model::Config.xml_adapter
    Lutaml::Model::Config.xml_adapter_type = :moxml
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard"><title language="en">Fixture</title></bibdata>
        <sections>
          <terms id="alpha_terms" displayorder="1"><p>Alpha introduction.</p></terms>
          <terms id="beta_terms" displayorder="2"><p>Beta introduction.</p></terms>
        </sections>
      </metanorma>
    XML
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(
                            Metanorma::Iso::Document::Root.from_xml(xml),
                          ))

    expect(page.css("main #alpha_terms, main #beta_terms").map { |n| n["id"] })
      .to eq(%w[alpha_terms beta_terms])
    expect(page.at_css("main #beta_terms").text).to include("Beta introduction.")
  ensure
    Lutaml::Model::Config.xml_adapter = previous
  end
end
