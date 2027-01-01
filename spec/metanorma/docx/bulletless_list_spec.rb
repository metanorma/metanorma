# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"
require "metanorma/docx"

# Presentation XML of one clause with bulletless and ordinary lists,
# including a nested ordinary list and a list inside a table cell.
module BulletlessDocxFixture
  XML = <<~XML
    <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
    <bibdata type="standard"><title language="en" type="main">Bulletless probe</title></bibdata>
    <sections><clause id="c1" displayorder="1"><fmt-title depth="1">1.<tab/>Body</fmt-title>
    <ul id="U1" type="nobullet">
    <li id="u1a"><fmt-name><semx element="autonum" source="u1a"></semx></fmt-name><p id="p1">No bullet one</p></li>
    <li id="u1b"><fmt-name><semx element="autonum" source="u1b"></semx></fmt-name><p id="p2">No bullet two</p></li>
    </ul>
    <ul id="U2" type="no-bullet">
    <li id="u2a"><fmt-name><semx element="autonum" source="u2a"></semx></fmt-name><p id="p3">Also no bullet</p></li>
    </ul>
    <ol id="O1" type="none">
    <li id="o1a"><fmt-name><semx element="autonum" source="o1a"></semx></fmt-name><p id="p4">No number one</p></li>
    <li id="o1b"><fmt-name><semx element="autonum" source="o1b"></semx></fmt-name><p id="p5">No number two</p></li>
    </ol>
    <ul id="U3">
    <li id="u3a"><fmt-name><semx element="autonum" source="u3a">&#x2014;</semx></fmt-name><p id="p6">Bulleted</p>
    <ul id="U3N">
    <li id="u3n1"><fmt-name><semx element="autonum" source="u3n1">&#x2014;</semx></fmt-name><p id="p7">Nested bullet</p></li>
    </ul>
    </li>
    </ul>
    <ol id="O2" type="arabic">
    <li id="o2a"><fmt-name><semx element="autonum" source="o2a">1</semx><span class="fmt-label-delim">)</span></fmt-name><p id="p8">Numbered</p></li>
    </ol>
    <table id="T1" anchor="T1">
    <tbody><tr id="tr1"><td id="td1" valign="top" align="left"><ul id="TU" type="nobullet">
    <li id="tu1"><fmt-name><semx element="autonum" source="tu1"></semx></fmt-name><p id="p9">Cell no bullet</p></li>
    </ul></td></tr></tbody>
    </table>
    </clause></sections></metanorma>
  XML

  W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

  module_function

  def paragraphs
    @paragraphs ||= Dir.mktmpdir("bulletless-docx") do |dir|
      path = File.join(dir, "bulletless.docx")
      Metanorma::Docx::Adapter.new.convert(XML, path)
      doc = Zip::File.open(path) { |z| z.read("word/document.xml") }
      moxml_tree(doc, strict: true).xpath("//w:body//w:p", "w" => W)
        .reject { |p| style(p).to_s.start_with?("TOC") }
    end
  end

  def style(para)
    para.at_xpath("w:pPr/w:pStyle/@w:val", "w" => W)&.value
  end

  def num_id(para)
    para.at_xpath("w:pPr/w:numPr/w:numId/@w:val", "w" => W)&.value
  end

  # Paragraph text, with a tab shown as <TAB>.
  def text(para)
    para.xpath(".//w:t | .//w:tab", "w" => W).map do |node|
      node.name == "tab" ? "<TAB>" : node.text
    end.join
  end

  def para_for(needle)
    paragraphs.find { |p| text(p).include?(needle) }
  end
end

RSpec.describe "bulletless lists in DOCX" do
  let(:fixture) { BulletlessDocxFixture }

  it "renders a nobullet unordered list as plain paragraphs without markers" do
    %w(No\ bullet\ one No\ bullet\ two).each do |item|
      para = fixture.para_for(item)
      expect(fixture.text(para)).to eq(item)
      expect(fixture.num_id(para)).to be_nil
      expect(fixture.style(para)).to eq("BodyText")
    end
  end

  it "renders no-bullet and none lists without markers or numbering" do
    %w(Also\ no\ bullet No\ number\ one No\ number\ two).each do |item|
      para = fixture.para_for(item)
      expect(fixture.text(para)).to eq(item)
      expect(fixture.num_id(para)).to be_nil
      expect(fixture.style(para)).to eq("BodyText")
    end
  end

  it "keeps the literal marker on an ordinary unordered list" do
    para = fixture.para_for("Bulleted")
    expect(fixture.text(para)).to eq("\u2014<TAB>Bulleted")
    expect(fixture.style(para)).to eq("ListContinue1")
  end

  it "keeps the literal label and tab on an ordinary ordered list" do
    para = fixture.para_for("Numbered")
    expect(fixture.text(para)).to eq("1)<TAB>Numbered")
    expect(fixture.style(para)).to eq("ListNumber1")
  end

  it "keeps the marker of an ordinary list nested in a bulletless item" do
    para = fixture.para_for("Nested bullet")
    expect(fixture.text(para)).to eq("\u2014<TAB>Nested bullet")
    expect(fixture.style(para)).to eq("ListContinue2")
  end

  it "renders a bulletless list in a table cell without numbering" do
    para = fixture.para_for("Cell no bullet")
    expect(fixture.text(para)).to eq("Cell no bullet")
    expect(fixture.num_id(para)).to be_nil
  end
end
