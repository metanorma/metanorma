# frozen_string_literal: true

require "spec_helper"
require "metanorma/docx"
require "nokogiri"
require "tmpdir"
require "zip"

RSpec.describe Metanorma::Docx do
  def word_document(sections)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections>#{sections}</sections>
      </metanorma>
    XML
    Dir.mktmpdir do |dir|
      path = File.join(dir, "presentation.docx")
      described_class.convert(xml, path)
      document = Zip::File.open(path) { |zip| zip.read("word/document.xml") }
      Nokogiri::XML(document, &:strict)
    end
  end

  def word_text(node)
    node.xpath(".//w:t").text.gsub(/[[:space:]]+/, " ").strip
  end

  def terms
    <<~XML
      <terms id="terms"><fmt-title>Terms</fmt-title>
        <p>For the purposes of this document,</p>
        <ul><li><p>First definition</p></li></ul>
        <p>For the purposes of this document,</p>
        <ul><li><p>Second definition</p></li></ul>
      </terms>
    XML
  end

  def citations
    <<~XML
      <clause><p>See <eref id="ref" bibitemid="bib"><localityStack>
        <locality type="clause"><referenceFrom>1</referenceFrom></locality>
      </localityStack>OGC</eref><semx element="eref" source="ref">
        <fmt-xref target="bib">OGC</fmt-xref></semx>
        and <xref id="x" target="abc">ABC</xref><semx element="xref" source="x">
        <fmt-xref target="abc">ABC</fmt-xref></semx>.</p></clause>
    XML
  end

  def provision
    <<~XML
      <clause><requirement><fmt-provision>
        <table class="modspec" id="req"><tbody><tr><td>
          <semx element="description">Start <tt>code</tt>
            <ol><li><p>List item</p></li></ol>
            <sourcecode>example()</sourcecode>
            <ul><li><p>Another item</p></li></ul>
            End
          </semx>
        </td></tr></tbody></table>
      </fmt-provision></requirement></clause>
    XML
  end

  def terms_content
    styles = %w[BodyText ListContinue1]
    word_document(terms).xpath("//w:body/w:p").filter_map do |para|
      style = para.at_xpath("w:pPr/w:pStyle")&.[]("w:val")
      [style, word_text(para)] if styles.include?(style)
    end
  end

  it "keeps each terms introduction with its own list in document order" do
    intro = ["BodyText", "For the purposes of this document,"]
    expect(terms_content).to eq([
      intro, ["ListContinue1", "First definition"],
      intro, ["ListContinue1", "Second definition"]
    ])
  end

  it "prints each eref and xref once as the formatted hyperlink" do
    para = word_document(citations).at_xpath("//w:p[w:hyperlink]")
    links = para.xpath("w:hyperlink").map { |l| [l["w:anchor"], word_text(l)] }
    expect([word_text(para), links])
      .to eq(["See OGC and ABC.", [%w[bib OGC], %w[abc ABC]]])
  end

  it "keeps inline text, lists and source code in the provision cell" do
    paragraphs = word_document(provision).at_xpath("//w:tc").xpath("w:p")
    expect(paragraphs.map { |para| word_text(para) }).to eq([
      "Start code", "List item", "example()", "Another item", "End"
    ])
  end
end
