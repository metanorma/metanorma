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
end
