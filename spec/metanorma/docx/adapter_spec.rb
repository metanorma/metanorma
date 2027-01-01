# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"
require "zip"
require "nokogiri"
require "metanorma/docx"
require_relative "../../../script/docx_content_check"

# Converts the fixture once for the whole file: a conversion takes seconds.
module BasicDocxFixture
  FIXTURE = File.expand_path("fixtures/basic.presentation.xml", __dir__)

  # Body text of the fixture, in document order. Each string occurs once
  # (a Regexp matches a whole line).
  BODY = [
    "Bare text of the scope clause", "the Metanorma site",
    "A second paragraph cites",
    /\Asample term\z/, "alternative term", "Definition of the sample term.",
    "Note of the sample term.", "Example of the sample term.",
    "Table 1", "Captioned table with merged cells", "Merged rows",
    "Merged columns", "Cell B2", "Cell C2", "Cell A3", "Cell B3", "Cell C3",
    "Note after the first table.", "Text of an untitled subclause.",
    "Table 2", "Second captioned table", "Head one", "Head two",
    "Value one", "Value two", "Note after the second table.",
    "Figure 1", "First figure", "Figure 2", "Second figure with a key",
    "Footnote of the second figure.", "Key text of the second figure.",
    "Second key entry.", "Note of the second figure.", "An inline image",
    "First item", "Nested item one", "Nested item two", "Second item",
    "Ordered one", "Ordered nested", "Ordered two",
    "Term one", "Definition of term one.", "Term two",
    "Definition of term two.",
    "is the sum;", "is the first value.", "Inline math",
    'puts "hello"', "Code sample",
    "First reference title", "Second reference title"
  ].freeze

  HEADINGS = ["Scope", "Terms and definitions", "Tables", "Figures", "Lists",
              "Formulas", "Code", "Bibliography"].freeze

  FOOTNOTES = ["Text of the first footnote.", "Text of the second footnote.",
               "Footnote of the code sample."].freeze

  W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  M = "http://schemas.openxmlformats.org/officeDocument/2006/math"
  R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
  REL = "http://schemas.openxmlformats.org/package/2006/relationships"
  CT = "http://schemas.openxmlformats.org/package/2006/content-types"

  module_function

  def docx_path
    @docx_path ||= begin
      dir = Dir.mktmpdir("basic-docx")
      at_exit { FileUtils.remove_entry(dir) }
      path = File.join(dir, "basic.docx")
      Metanorma::Docx.convert(FIXTURE, path)
      path
    end
  end

  def parts
    @parts ||= Zip::File.open(docx_path) do |zip|
      zip.entries.reject(&:directory?).to_h do |e|
        [e.name, e.get_input_stream(&:read)]
      end
    end
  end

  def xml(name)
    Nokogiri::XML(parts.fetch(name), &:strict)
  end

  def document
    @document ||= xml("word/document.xml")
  end

  # One line per body paragraph and per table cell paragraph.
  def body_lines
    @body_lines ||= document.xpath("//w:body//w:p", "w" => W).map do |p|
      p.xpath(".//w:t", "w" => W).map(&:text).join.strip
    end
  end

  def styled_lines(style)
    document.xpath("//w:body/w:p[w:pPr/w:pStyle[@w:val='#{style}']]",
                   "w" => W).map do |p|
      p.xpath(".//w:t",
              "w" => W).map(&:text).join.strip
    end
  end

  # Positions of +needle+ (a String within a line, or a Regexp) in the
  # body lines.
  def positions(needle)
    body_lines.each_index.select do |i|
      line = body_lines[i]
      needle.is_a?(Regexp) ? needle.match?(line) : line.include?(needle)
    end
  end

  def footnote_texts
    xml("word/footnotes.xml").xpath("//w:footnote[not(@w:type)]", "w" => W)
      .map { |f| f.xpath(".//w:t", "w" => W).map(&:text).join.strip }
  end

  def relationship_targets(rels_part)
    base = File.dirname(rels_part.sub(%r{_rels/[^/]+\z}, "x"))
    xml(rels_part).xpath("//r:Relationship[not(@TargetMode='External')]",
                         "r" => REL).map do |rel|
      # Windows puts its drive in front: "D:/word/styles.xml"
      File.expand_path(rel["Target"], "/#{base}").sub(%r{\A(?:[A-Z]:)?/}i, "")
    end
  end

  def content_type_covered?(name)
    types = xml("[Content_Types].xml")
    types.at_xpath("//c:Override[@PartName='/#{name}']", "c" => CT) ||
      types.at_xpath("//c:Default[@Extension='#{name[%r{\.([^./]+)\z}, 1]}']",
                     "c" => CT)
  end
end

# An annex whose subclauses nest two levels deep. Standoc parses the
# subclauses as AnnexSection, as it does the annex.
module AnnexDocxFixture
  XML = <<~XML
    <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
    <bibdata type="standard"><title language="en" type="main">Annex probe</title></bibdata>
    <sections><clause id="c1" displayorder="1"><fmt-title depth="1">1.<tab/>Body</fmt-title><p id="p0">Body text.</p></clause></sections>
    <annex id="a1" obligation="normative" displayorder="2"><fmt-title>Annex A<br/>(normative)<br/>Ann</fmt-title>
    <clause id="a1-1"><fmt-title depth="2">A.1.<tab/>First sub</fmt-title><p id="p1">First text.</p>
    <clause id="a1-1-1"><fmt-title depth="3">A.1.1.<tab/>Deeper</fmt-title><p id="p2">Deeper text.</p></clause></clause>
    <clause id="a1-2"><fmt-title depth="2">A.2.<tab/>Second sub</fmt-title><p id="p3">Second text.</p></clause>
    </annex></metanorma>
  XML

  # Longest first, so "A.1.1." is not taken for "A.1.".
  NUMBERS = ["A.1.1.", "Annex A", "A.1.", "A.2."].freeze
  NS = { "w" => BasicDocxFixture::W }.freeze

  module_function

  # Heading number => [style, page break just before it?], for the body
  # headings (not their ToC entries).
  def headings
    @headings ||= begin
      paras = body_paragraphs
      paras.each_with_index.with_object({}) do |(p, i), out|
        number = heading_number(p)
        out[number] ||= [style(p), page_break?(paras[i - 1])] if number
      end
    end
  end

  def heading_number(para)
    return if style(para).start_with?("TOC")

    text = para.xpath(".//w:t", NS).map(&:text).join
    NUMBERS.find { |n| text.start_with?(n) }
  end

  def style(para)
    para.at_xpath("w:pPr/w:pStyle/@w:val", NS)&.value.to_s
  end

  def page_break?(para)
    !para&.at_xpath(".//w:br[@w:type='page']", NS).nil?
  end

  def body_paragraphs
    Dir.mktmpdir("annex-docx") do |dir|
      path = File.join(dir, "annex.docx")
      Metanorma::Docx::Adapter.new.convert(XML, path)
      Nokogiri::XML(Zip::File.open(path) { |z| z.read("word/document.xml") })
        .xpath("//w:body/w:p", NS)
    end
  end
end

# A pseudocode figure whose content is paragraphs, and an index section
# with its own title.
module FigureIndexFixture
  FIXTURE = File.expand_path("fixtures/figure_index.presentation.xml",
                             __dir__)
  NS = { "w" => BasicDocxFixture::W }.freeze

  module_function

  BODY_PARAGRAPHS =
    "//w:body//w:p[not(w:pPr/w:pStyle[starts-with(@w:val, 'TOC')])]"

  # Body paragraph texts, ToC entries left out.
  def body_lines
    @body_lines ||= Dir.mktmpdir("figure-index-docx") do |dir|
      path = File.join(dir, "figure_index.docx")
      Metanorma::Docx.convert(FIXTURE, path)
      Nokogiri::XML(Zip::File.open(path) { |z| z.read("word/document.xml") })
        .xpath(BODY_PARAGRAPHS, NS)
        .map { |p| p.xpath(".//w:t", NS).map(&:text).join.strip }
    end
  end

  # Index of the one body line holding +text+ (nil unless exactly one).
  def position(text)
    hits = body_lines.each_index.select { |i| body_lines[i].include?(text) }
    hits.first if hits.one?
  end
end

# An OGC standard in presentation XML: boilerplate, keywords and
# submitting-organization clauses, a term with its source, a formula with
# its "where" list, a modspec table and rendered bibliography entries.
module OgcDocxFixture
  FIXTURE = File.expand_path("fixtures/ogc.presentation.xml", __dir__)
  NS = { "w" => BasicDocxFixture::W }.freeze

  module_function

  def result
    @result ||= Dir.mktmpdir("ogc-docx") do |dir|
      docx_path = File.join(dir, "ogc.docx")
      Metanorma::Docx.convert(FIXTURE, docx_path)
      document = Zip::File.open(docx_path) { |z| z.read("word/document.xml") }
      { paragraphs: Nokogiri::XML(document).xpath("//w:body//w:p", NS),
        check: DocxContentCheck.check(FIXTURE, docx_path) }
    end
  end

  def check
    result[:check]
  end

  def lines
    @lines ||= result[:paragraphs].reject do |p|
      p.at_xpath("w:pPr/w:pStyle[starts-with(@w:val, 'TOC')]", NS)
    end.map { |p| p.xpath(".//w:t", NS).map(&:text).join.strip }
  end

  def position(text)
    lines.index { |line| line.include?(text) }
  end
end

# Boilerplate statements of each kind (as ISO and ITU presentation XML
# write them), ahead of a ToC, a foreword and one clause.
module BoilerplateDocxFixture
  XML = <<~XML
    <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
    <bibdata type="standard"><title language="en" type="main">Boilerplate probe</title></bibdata>
    <boilerplate><copyright-statement><clause id="bp-copyright" anchor="bp-copyright" inline-header="false"><title id="t1">COPYRIGHT PROTECTED DOCUMENT</title><fmt-title depth="1"><semx element="title" source="t1">COPYRIGHT PROTECTED DOCUMENT</semx></fmt-title>
    <p id="bp-year">© Probe 2026</p><p id="bp-message">All rights reserved.</p></clause></copyright-statement>
    <license-statement><clause id="bp-license"><fmt-title depth="1">LICENSE TITLE</fmt-title><p id="bp-license-p">License text.</p></clause></license-statement>
    <legal-statement><clause id="bp-legal"><fmt-title depth="1">LEGAL TITLE</fmt-title><p id="bp-legal-p">Legal text.</p>
    <clause id="bp-legal-sub"><fmt-title depth="2">LEGAL SUBTITLE</fmt-title><p id="bp-legal-sub-p">Legal subclause text.</p></clause></clause></legal-statement>
    <feedback-statement><p id="bp-feedback">Feedback text.</p></feedback-statement></boilerplate>
    <preface><clause type="toc" id="toc" displayorder="1"><fmt-title depth="1">Contents</fmt-title></clause>
    <foreword id="fwd" displayorder="2"><fmt-title depth="1">Foreword</fmt-title><p id="fwd-p">Foreword text.</p></foreword></preface>
    <sections><clause id="c1" displayorder="3"><fmt-title depth="1">1.<tab/>Body</fmt-title><p id="p0">Body text.</p></clause></sections>
    </metanorma>
  XML

  TITLES = ["COPYRIGHT PROTECTED DOCUMENT", "LICENSE TITLE", "LEGAL TITLE",
            "LEGAL SUBTITLE"].freeze
  TEXTS = ["© Probe 2026", "All rights reserved.", "License text.",
           "Legal text.", "Legal subclause text.", "Feedback text."].freeze
  NS = { "w" => BasicDocxFixture::W }.freeze

  module_function

  def result
    @result ||= Dir.mktmpdir("boilerplate-docx") do |dir|
      xml_path = File.join(dir, "boilerplate.presentation.xml")
      docx_path = File.join(dir, "boilerplate.docx")
      File.write(xml_path, XML)
      Metanorma::Docx.convert(xml_path, docx_path)
      document = Zip::File.open(docx_path) { |z| z.read("word/document.xml") }
      { paragraphs: Nokogiri::XML(document).xpath("//w:body/w:p", NS),
        check: DocxContentCheck.check(xml_path, docx_path) }
    end
  end

  def lines
    result[:paragraphs].map { |p| p.xpath(".//w:t", NS).map(&:text).join.strip }
  end

  def styles
    result[:paragraphs].map do |p|
      p.at_xpath("w:pPr/w:pStyle/@w:val", NS)&.value.to_s
    end
  end

  def toc_entry?(index)
    styles[index].match?(/\ATOC\d\z/)
  end

  # Index of the first body paragraph whose text is +text+, ToC entries
  # left out.
  def position(text)
    lines.each_index.find { |i| lines[i] == text && !toc_entry?(i) }
  end

  def style_of(text)
    styles[position(text)]
  end

  def page_break_between?(from, to)
    result[:paragraphs][position(from)..position(to)].any? do |p|
      p.at_xpath(".//w:br[@w:type='page']", NS)
    end
  end
end

RSpec.describe Metanorma::Docx::Adapter do
  let(:fixture) { BasicDocxFixture }

  describe "the DOCX package" do
    it "starts with the zip signature" do
      expect(File.binread(fixture.docx_path, 2)).to eq("PK")
    end

    it "has the parts a Word package needs" do
      expect(fixture.parts.keys).to include(
        "[Content_Types].xml", "_rels/.rels", "word/document.xml",
        "word/_rels/document.xml.rels", "word/styles.xml",
        "word/footnotes.xml"
      )
    end

    it "has only well-formed XML parts" do
      xml_parts = fixture.parts.keys.grep(/\.(xml|rels)\z/)
      expect(xml_parts.reject { |p| fixture.xml(p).errors.empty? }).to be_empty
    end

    it "resolves every internal relationship to a part" do
      targets = fixture.parts.keys.grep(%r{_rels/.+\.rels\z})
        .flat_map { |rels| fixture.relationship_targets(rels) }
      expect(targets - fixture.parts.keys).to be_empty
    end

    it "declares a content type for every part" do
      untyped = fixture.parts.keys.reject do |name|
        name == "[Content_Types].xml" || fixture.content_type_covered?(name)
      end
      expect(untyped).to be_empty
    end
  end

  describe "the fixture content" do
    it "has every body text exactly once" do
      counts = BasicDocxFixture::BODY.to_h { |t| [t, fixture.positions(t).size] }
      expect(counts.reject { |_, n| n == 1 }).to be_empty
    end

    it "keeps the body text in document order" do
      order = BasicDocxFixture::BODY.map { |t| fixture.positions(t).first }
      expect(order.compact).to eq(order.compact.sort)
    end

    it "has the clause headings in order" do
      headings = fixture.styled_lines("Heading1").map do |h|
        h.sub(/\A[\d.]+/, "")
      end
      expect(headings).to eq(BasicDocxFixture::HEADINGS)
    end

    it "keeps an untitled, not inline-header clause number as a heading" do
      expect(fixture.styled_lines("Heading2")).to eq(["3.1."])
    end

    it "writes the title on the cover and the body title in place" do
      expect(fixture.styled_lines("Title"))
        .to eq(["Basic DOCX converter fixture"] * 2)
    end

    it "writes each footnote once as a Word footnote" do
      expect(fixture.footnote_texts).to eq(BasicDocxFixture::FOOTNOTES)
    end

    it "references each Word footnote from the body" do
      refs = fixture.document.xpath("//w:footnoteReference",
                                    "w" => BasicDocxFixture::W)
      expect(refs.size).to eq(BasicDocxFixture::FOOTNOTES.size)
    end

    it "draws the three images" do
      drawings = fixture.document.xpath("//w:drawing", "w" => BasicDocxFixture::W)
      expect(drawings.size).to eq(3)
    end

    it "writes the display formula and the inline math as Word math" do
      math = fixture.document.xpath("//m:oMath", "m" => BasicDocxFixture::M)
        .map { |m| m.xpath(".//m:t", "m" => BasicDocxFixture::M).map(&:text).join }
      expect(math).to include(a_string_starting_with("r=s+t"), "x2")
    end

    it "merges the cells the table merges" do
      merges = %w[gridSpan vMerge].to_h do |name|
        [name, fixture.document.xpath("//w:tc/w:tcPr/w:#{name}",
                                      "w" => BasicDocxFixture::W).size]
      end
      expect(merges).to eq("gridSpan" => 1, "vMerge" => 2)
    end

    it "keeps the formula key as key paragraphs" do
      expect(fixture.styled_lines("KeyText")).to include(
        "is the sum;", "is the first value.",
        "Footnote of the second figure.", "Key text of the second figure."
      )
    end

    it "leads each bullet item with its presentation label" do
      items = ["First item", "Nested item one", "Nested item two",
               "Second item"]
      expect(items.map { |i| fixture.body_lines.find { |l| l.end_with?(i) } })
        .to eq(items.map { |i| "—#{i}" })
    end

    it "loses nothing by the content check" do
      report = DocxContentCheck.check(BasicDocxFixture::FIXTURE,
                                      fixture.docx_path)
      expect(report["ok"]).to be(true)
    end
  end

  describe "figure paragraphs and the index title" do
    let(:positions) do
      lambda do |texts|
        texts.to_h { |t| [t, FigureIndexFixture.position(t)] }
      end
    end

    it "writes a pseudocode figure's paragraphs once, before its caption" do
      found = positions.call(%w[PSEUDO_LINE_ONE PSEUDO_LINE_TWO] +
                             ["Figure 1", "AFTER_TEXT"])
      expect(found.values.all? && found.values == found.values.sort)
        .to be(true), found.inspect
    end

    it "keeps repeated identical id-less paragraphs and lists in a figure" do
      lines = FigureIndexFixture.body_lines
      caption = lines.index("Figure 2")
      before = lines[0...caption]
      expect([before.count("DUP_LINE"), before.count("DUP_ITEM")])
        .to eq([3, 2]), lines.inspect
    end

    it "writes the index title once, before its entries" do
      found = positions.call(%w[INDEX_TITLE INDEX_ENTRY])
      expect(found.values.all? && found.values == found.values.sort)
        .to be(true), found.inspect
    end
  end

  describe "boilerplate statements" do
    let(:bp) { BoilerplateDocxFixture }

    it "writes every statement title and paragraph once" do
      all = bp::TITLES + bp::TEXTS
      expect(all.to_h { |t| [t, bp.lines.count(t)] })
        .to eq(all.to_h { |t| [t, 1] })
    end

    it "writes them in source order between the title and the ToC" do
      order = ["Boilerplate probe", *bp::TITLES, "Feedback text.",
               "Contents", "Foreword"].map { |t| bp.position(t) }
      expect(order.all? && order == order.sort).to be(true), order.inspect
    end

    it "titles them in the boilerplate heading style, outside the outline" do
      expect(bp::TITLES.map { |t| bp.style_of(t) }.uniq)
        .to eq(["BoilerplateHeading"])
    end

    it "keeps the boilerplate titles out of the ToC entries" do
      toc = bp.lines.each_index.select { |i| bp.toc_entry?(i) }
        .map { |i| bp.lines[i] }
      expect(toc).to satisfy("list the foreword and no boilerplate title") { |t|
        t.any?(/Foreword/) && t.grep(Regexp.union(bp::TITLES)).empty?
      }
    end

    it "breaks the page before the ToC" do
      expect(bp.page_break_between?("Feedback text.", "Contents")).to be(true)
    end

    it "loses nothing by the content check" do
      expect(bp.result[:check]["ok"]).to be(true), bp.result[:check].inspect
    end
  end

  describe "annex subclauses" do
    let(:headings) { AnnexDocxFixture.headings }

    it "breaks the page before the annex only" do
      expect(headings.transform_values(&:last))
        .to eq("Annex A" => true, "A.1." => false, "A.1.1." => false,
               "A.2." => false)
    end

    it "nests annex subclause headings by depth" do
      expect(headings.transform_values(&:first))
        .to eq("Annex A" => "Heading1", "A.1." => "Heading2",
               "A.1.1." => "Heading3", "A.2." => "Heading2")
    end
  end

  describe "an OGC standard" do
    let(:ogc) { OgcDocxFixture }

    [
      "Copyright notice", "License Agreement", "Keywords",
      "Submitting Organizations", "Depth two subclause",
      "Copyright text of the OGC fixture.", "ogcdoc, fixture keyword",
      "Fixture Organization One", "Abstraction of real world phenomena.",
      "First reference title", "Second reference title",
      "/ogc/recommendation/wfs/2", "Permission 1"
    ].each do |text|
      it "writes #{text.inspect}" do
        expect(ogc.position(text)).not_to be_nil
      end
    end

    it "writes the term's source line" do
      expect(ogc.lines.grep(/\ASOURCE: .*Fixture Ref 1/)).not_to be_empty
    end

    it "writes the formula \"where\" paragraph before its symbol list" do
      expect(ogc.position("where")).to be < ogc.position("is the sum;")
    end

    it "loses nothing by the content check, in order" do
      expect(ogc.check["ok"]).to be(true), ogc.check.inspect
    end
  end
end
