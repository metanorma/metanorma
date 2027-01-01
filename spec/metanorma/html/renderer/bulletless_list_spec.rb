# frozen_string_literal: true

require "spec_helper"
require "nokogiri"
require "metanorma/html/generator"

# Bulletless lists (type nobullet / no-bullet / none) must not render a
# list marker, in presentation XML or in HTML (metanorma/metanorma-pdfa#103).
RSpec.describe "bulletless lists in HTML" do
  def document_xml(lists)
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><title language="en">test</title><language>en</language></bibdata>
      <sections><clause id="S"><title>Scope</title>#{lists}</clause></sections>
      </iso-standard>
    XML
  end

  def render(lists)
    pres = IsoDoc::PresentationXMLConvert.new(
      semanticxmlinsert: "false", output_formats: { html: "html" },
    ).convert("test", document_xml(lists), true)
    model = Metanorma::Standoc::Document::Root.from_xml(pres)
    html = Metanorma::Html::Generator.generate(model)
    [pres, Nokogiri::HTML(html)]
  end

  it "suppresses unordered list markers" do
    pres, html = render(
      '<ul id="U1" type="nobullet"><li id="L1"><p id="P1">Item</p></li></ul>',
    )
    pres_doc = Nokogiri::XML(pres)
    expect(pres_doc.at("//xmlns:li[@id='L1']/xmlns:fmt-name").text.strip).to eq("")
    expect(html.at_css("ul#U1")["class"]).to include("mn-labeled-list")
    expect(html.css("#U1 .li-label")).to be_empty
    expect(html.at_css("ul#U1").text).not_to include("—")
  end

  it "suppresses ordered list markers" do
    pres, html = render(
      '<ol id="O1" type="no-bullet"><li id="L1"><p id="P1">Item</p></li></ol>',
    )
    pres_doc = Nokogiri::XML(pres)
    expect(pres_doc.at("//xmlns:li[@id='L1']/xmlns:fmt-name").text.strip).to eq("")
    expect(html.at_css("ol#O1")["class"]).to include("mn-labeled-list")
    expect(html.css("#O1 .li-label")).to be_empty
  end

  it "maps the no-bullet AsciiDoc spellings to a list type" do
    {
      '[type="none"]' => "none",
      "[none]" => "none",
      "[no-bullet]" => "no-bullet",
    }.each do |attribute, type|
      input = "#{ASCIIDOC_BLANK_HDR}#{attribute}\n* Item\n"
      xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
      expect(xml.xpath("//xmlns:ul/@type").map(&:value))
        .to eq([type]), "for #{attribute}"
    end
  end
end
