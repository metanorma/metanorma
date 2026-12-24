# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"
require "nokogiri"
require "metanorma/docx"

# Content the basic converter must not drop (metanorma/metanorma#1930).
RSpec.describe Metanorma::Docx do
  def doc_title
    '<title language="en" type="main">Doc title</title>'
  end

  def page_breaks(paragraphs)
    paragraphs.count { |p| p.at_xpath(".//w:br[@w:type='page']") }
  end

  def convert(bibdata: "", extension: "", preface: "",
              body: '<p id="p1">Body.</p>')
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard">#{doc_title}#{bibdata}</bibdata>
        #{extension}#{preface}
        <sections><clause id="c1" displayorder="9">
          <fmt-title id="t1" depth="1">1. Scope</fmt-title>#{body}
        </clause></sections>
      </metanorma>
    XML
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.docx")
      described_class.convert(xml, path)
      document = Zip::File.open(path) { |z| z.read("word/document.xml") }
      Nokogiri::XML(document).xpath("//w:body//w:p")
    end
  end

  def lines(paragraphs)
    paragraphs.map { |p| p.xpath(".//w:t").map(&:text).join }.reject(&:empty?)
  end

  describe "cover" do
    def cover_bibdata
      <<~XML
        <uri type="xml">https://example.org/paper.xml</uri>
        <uri>https://example.org/paper</uri>
        <docidentifier primary="true" type="Ribose">RR 9001:2026</docidentifier>
        <docidentifier type="URN">urn:ribose:9001</docidentifier>
        <date type="published"><on>2026-01-15</on></date>
        <date type="updated"><on>2026-02-01T00:00:00Z</on></date>
        <contributor><role type="author"/>
          <person><name><completename>Jane Author</completename></name>
            <affiliation><organization><name>Example Org</name></organization></affiliation>
          </person></contributor>
        <contributor><role type="editor"/>
          <person><name><forename>Ed</forename><surname>Itor</surname></name></person></contributor>
        <contributor><role type="author"><description>committee</description></role>
          <organization><name>Ribose</name>
            <subdivision type="Technical committee"><name>DATETIME</name></subdivision>
          </organization></contributor>
        <edition language="">7</edition><edition language="en">Version 7</edition>
        <version><revision-date>2026-02-02</revision-date><draft>0.3</draft></version>
        <language current="true">en</language>
        <status><stage>draft-standard</stage><stage language="en">Draft Standard</stage></status>
        <ext><doctype>best-practices</doctype><doctype language="en">Best Practices</doctype>
          <security>Confidential</security><recipient>Example Recipient</recipient></ext>
      XML
    end

    def cover_lines
      ["Doc title", "RR 9001:2026", "Version 7", "Revision date: 2026-02-02",
       "Draft 0.3", "Draft Standard", "Best Practices",
       "Published: 2026-01-15", "Updated: 2026-02-01",
       "Technical committee: DATETIME",
       "Author: Jane Author (Example Org)", "Editor: Ed Itor",
       "Confidential", "Example Recipient", "https://example.org/paper"]
    end

    it "lists the bibdata of the document ahead of the contents" do
      cover = lines(convert(bibdata: cover_bibdata))

      expect(cover.take_while { |l| l != "Contents" }).to eq cover_lines
    end

    def valueless_bibdata
      <<~XML
        <docidentifier primary="true" type="X">:2020</docidentifier>
        <date type="published"><on>2018-10-31</on></date>
        <version>2018-10-31T00:00:00Z</version>
        <status><stage>published</stage></status>
        <ext><doctype>best-practices</doctype></ext>
      XML
    end

    it "omits an unnumbered identifier, repeated date and raw slugs" do
      written = lines(convert(bibdata: valueless_bibdata))

      expect(written.take_while { |l| l != "Contents" })
        .to eq ["Doc title", "Best Practices", "Published: 2018-10-31"]
    end

    it "keeps the title on the cover when the body repeats it" do
      paragraphs = convert(body: '<p class="zzSTDTitle1">Body title.</p>')

      expect(lines(paragraphs).first(2)).to eq ["Doc title", "Contents"]
    end

    it "labels a bare edition number" do
      paragraphs = convert(bibdata: '<edition language="">7</edition>')

      expect(lines(paragraphs)).to include "Edition 7"
    end

    it "adds no cover page for a title alone" do
      paragraphs = convert

      expect([lines(paragraphs).first(2), page_breaks(paragraphs)])
        .to eq [["Doc title", "Contents"], 1]
    end
  end

  describe "requirement, recommendation and permission" do
    def provision(tag)
      <<~XML
        <#{tag} id="r1"><identifier>/req/one</identifier>
          <description><p>Statement of the #{tag}.</p></description>
          <fmt-name>#{tag.capitalize} 1</fmt-name>
          <fmt-provision><p>Statement of the #{tag}.</p></fmt-provision>
        </#{tag}>
      XML
    end

    %w[requirement recommendation permission].each do |tag|
      it "writes the #{tag} name and its provision once" do
        paragraphs = convert(body: provision(tag))

        expect(lines(paragraphs).last(2))
          .to eq ["#{tag.capitalize} 1", "Statement of the #{tag}."]
      end
    end
  end

  describe "cross-reference with its own text" do
    def twin(tag, attributes)
      "<p>See <#{tag} #{attributes} id=\"x1\">custom words</#{tag}>" \
        "<semx element=\"#{tag}\" source=\"x1\">" \
        "<fmt-xref target=\"c1\">custom words</fmt-xref></semx>.</p>"
    end

    { "xref" => 'target="c1"', "eref" => 'bibitemid="c1"' }
      .each do |tag, attributes|
      it "writes the #{tag} text once" do
        paragraphs = convert(body: twin(tag, attributes))

        expect(lines(paragraphs).last).to eq "See custom words."
      end
    end
  end

  describe "term source with its own text" do
    def term
      <<~XML
        <terms id="t9"><term id="term1"><fmt-preferred><p>word</p></fmt-preferred>
          <fmt-termsource status="identical">[SOURCE: <semx element="source" source="s1"><origin bibitemid="R1" type="inline" citeas="ISO 1" id="o1">ISO 1 title</origin><semx element="origin" source="o1"><fmt-xref type="inline" target="R1">ISO 1 title</fmt-xref></semx></semx>]</fmt-termsource>
        </term></terms>
      XML
    end

    it "writes the origin text once" do
      paragraphs = convert(body: term)

      expect(lines(paragraphs).last).to eq "[SOURCE: ISO 1 title]"
    end
  end

  describe "sourcecode callout key" do
    def listing
      <<~XML
        <sourcecode id="s1"><body>x = 1 </body>
          <callout-annotation id="a1" anchor="k1"><p>Callout explanation.</p></callout-annotation>
          <fmt-sourcecode id="f1">x = 1 <callout target="k1">1</callout><dl><fmt-name>Key</fmt-name><dt id="k1">1</dt><dd><p>Callout explanation.</p></dd></dl></fmt-sourcecode></sourcecode>
      XML
    end

    def table_cell
      "<table id=\"t2\"><tbody><tr><td>#{listing}</td></tr></tbody></table>"
    end

    def key_lines(body)
      lines(convert(body: body)).last(3)
    end

    it "writes the key title, number and explanation once" do
      expect(key_lines(listing)).to eq ["Key", "1", "Callout explanation."]
    end

    it "writes the key of a listing in a table cell" do
      expect(key_lines(table_cell))
        .to eq ["Key", "1", "Callout explanation."]
    end
  end

  describe "table of contents" do
    def preface
      %w[abstract acknowledgements executivesummary].map.with_index do |tag, i|
        "<#{tag} id=\"p#{i}\" displayorder=\"#{i + 1}\">" \
          "<fmt-title depth=\"1\">#{tag.capitalize}</fmt-title>" \
          "<p>Text.</p></#{tag}>"
      end.join
    end

    def nested
      '<clause id="c2"><fmt-title depth="2">1.1. Two</fmt-title>' \
        '<clause id="c3"><fmt-title depth="3">1.1.1. Three</fmt-title>' \
        "<p>Deep.</p></clause></clause>"
    end

    def levels(count)
      "<metanorma-extension><presentation-metadata>" \
        "<doc-toc-heading-levels>#{count}</doc-toc-heading-levels>" \
        "</presentation-metadata></metanorma-extension>"
    end

    def toc(paragraphs)
      paragraphs.select do |p|
        p.at_xpath("./w:pPr/w:pStyle")&.[]("w:val").to_s.match?(/\ATOC\d/)
      end
    end

    def entries(paragraphs)
      toc(paragraphs).map do |p|
        p.xpath(".//w:hyperlink/w:r/w:t").map(&:text)[0..-2].join
      end
    end

    def instruction(paragraphs)
      paragraphs.flat_map { |p| p.xpath(".//w:instrText").map(&:text) }
        .grep(/ TOC /).first
    end

    it "lists the titled preface sections" do
      paragraphs = convert(preface: "<preface>#{preface}</preface>")

      expect(entries(paragraphs))
        .to eq ["Abstract", "Acknowledgements", "Executivesummary", "1. Scope"]
    end

    it "stops at the document's heading levels" do
      paragraphs = convert(extension: levels(2), body: nested)

      expect([entries(paragraphs), instruction(paragraphs)])
        .to eq [["1. Scope", "1.1. Two"], ' TOC \o "1-2" \h \z ']
    end

    it "lists three levels when the document sets none" do
      expect(entries(convert(body: nested)))
        .to eq ["1. Scope", "1.1. Two", "1.1.1. Three"]
    end
  end

  describe "table with a note and a footnote" do
    def table
      '<table id="t1"><tbody><tr><td>Cell<fn reference="a" target="f1">' \
        "<p>Table footnote.</p></fn></td></tr></tbody>" \
        "<note><p>Table note.</p></note></table>"
    end

    it "writes the note before the footnote" do
      written = lines(convert(body: table))

      expect(written.grep(/Table (note|footnote)\./).join(" "))
        .to match(/note\..*footnote\./)
    end
  end

  describe "image with a relative path" do
    def svg
      '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10">' \
        '<rect width="10" height="10"/></svg>'
    end

    def xml_with_images
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
          <bibdata type="standard">#{doc_title}</bibdata>
          <sections><clause id="c1" displayorder="1">
            <figure id="f1"><image src="a.svg" mimetype="image/svg+xml"/></figure>
            <p>Inline <image src="a.svg" mimetype="image/svg+xml"/> image.</p>
          </clause></sections>
        </metanorma>
      XML
    end

    def write_sources(dir)
      File.write(File.join(dir, "a.svg"), svg)
      path = File.join(dir, "doc.presentation.xml")
      File.write(path, xml_with_images)
      path
    end

    def drawing_count(docx)
      document = Zip::File.open(docx) { |z| z.read("word/document.xml") }
      Nokogiri::XML(document).xpath("//w:drawing").size
    end

    # Converts from the repository root, away from the images' folder;
    # an XML string names no folder, so it comes with one.
    def drawings(input)
      Dir.mktmpdir do |dir|
        path = write_sources(dir)
        out = File.join(dir, "out.docx")
        if input == :path
          described_class.convert(path, out)
        else
          described_class.convert(xml_with_images, out, base_dir: dir)
        end
        drawing_count(out)
      end
    end

    it "is found beside the presentation XML file" do
      expect(drawings(:path)).to eq 2
    end

    it "is found in the base directory given with an XML string" do
      expect(drawings(:string)).to eq 2
    end
  end
end
