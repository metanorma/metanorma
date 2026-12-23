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
    "Basic DOCX converter fixture",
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
        [e.name, e.get_input_stream.read]
      end
    end
  end

  def xml(name)
    Nokogiri::XML(parts.fetch(name)) { |c| c.strict }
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
      File.expand_path(rel["Target"], "/#{base}").delete_prefix("/")
    end
  end

  def content_type_covered?(name)
    types = xml("[Content_Types].xml")
    types.at_xpath("//c:Override[@PartName='/#{name}']", "c" => CT) ||
      types.at_xpath("//c:Default[@Extension='#{name[%r{\.([^./]+)\z}, 1]}']",
                     "c" => CT)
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

    it "keeps the number of a clause that is untitled but not inline-header as a heading" do
      expect(fixture.styled_lines("Heading2")).to eq(["3.1."])
    end

    it "writes the body title in place, not a second title from bibdata" do
      expect(fixture.styled_lines("Title")).to eq(["Basic DOCX converter fixture"])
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

    it "loses nothing by the content check" do
      report = DocxContentCheck.check(BasicDocxFixture::FIXTURE,
                                      fixture.docx_path)
      expect(report["ok"]).to be(true)
    end
  end
end
