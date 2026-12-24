# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"
require "nokogiri"
require "metanorma/docx"

# The %{name} placeholders are the converter's own, not format strings.
# rubocop:disable Style/FormatStringToken

# Page header, footer, page numbers and logo of the basic converter
# (metanorma/metanorma#1930).
RSpec.describe Metanorma::Docx do
  def bibdata
    <<~XML
      <title language="en" type="main">Doc title</title>
      <docidentifier primary="true" type="X">X 9001</docidentifier>
      <contributor><role type="publisher"/><organization>
        <name>Example Publishing Ltd</name><abbreviation>EPL</abbreviation>
      </organization></contributor>
      <edition language="">2</edition><edition language="en">second edition</edition>
      <copyright><from>2026</from><owner><organization>
        <name>Example Holder</name></organization></owner></copyright>
    XML
  end

  def document(bib)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard">#{bib}</bibdata>
        <preface><foreword id="f" displayorder="2">
          <fmt-title id="t0" depth="1">Foreword</fmt-title><p>Before.</p>
        </foreword></preface>
        <sections><clause id="c1" displayorder="3">
          <fmt-title id="t1" depth="1">1. Scope</fmt-title><p>Body.</p>
        </clause></sections>
      </metanorma>
    XML
  end

  # The parts of the DOCX written for +options+, by name.
  def convert(bib: bibdata, **options)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.docx")
      described_class.convert(document(bib), path, **options)
      Zip::File.open(path) do |zip|
        zip.entries.to_h { |e| [e.name, e.get_input_stream(&:read)] }
      end
    end
  end

  def xml(parts, name)
    Nokogiri::XML(parts.fetch(name)).tap(&:remove_namespaces!)
  end

  # relationship id => part name
  def targets(parts)
    xml(parts, "word/_rels/document.xml.rels").xpath("//Relationship")
      .to_h { |r| [r["Id"], "word/#{r['Target']}"] }
  end

  def sections(parts)
    xml(parts, "word/document.xml").xpath("//sectPr")
  end

  # The lines of the header or footer that +section+ references as
  # +type+; tabs show as "|" and a PAGE field as "{PAGE}".
  def furniture(parts, section, kind, type = "default")
    ref = section.at_xpath("#{kind}Reference[@type='#{type}']")
    return unless ref

    part = xml(parts, targets(parts).fetch(ref["id"]))
    part.xpath("//p").map { |p| line(p) }.reject(&:empty?)
  end

  def line(paragraph)
    paragraph.xpath("./r").map do |run|
      next "|" if run.at_xpath("ptab")

      field = run.at_xpath("instrText")
      next "{#{field.text.strip}}" if field

      run.xpath("t").map(&:text).join
    end.join
  end

  def numbering(section)
    node = section.at_xpath("pgNumType")
    node && [node["fmt"], node["start"]]
  end

  describe "with nothing given" do
    def parts
      @parts ||= convert
    end

    def front
      sections(parts).first
    end

    it "heads the pages with the document identifier" do
      expect(furniture(parts, front, "header")).to eq ["|X 9001"]
    end

    it "foots them with copyright holder, year and page number" do
      expect(furniture(parts, front, "footer"))
        .to eq ["© Example Holder 2026|{PAGE}"]
    end

    it "leaves the first page without header and footer" do
      first = %w[header footer].map { |k| furniture(parts, front, k, "first") }

      expect([first, front.xpath("titlePg").size]).to eq [[[], []], 1]
    end

    it "numbers the front matter in roman and the body from 1" do
      expect(sections(parts).map { |s| numbering(s) })
        .to eq [["lowerRoman", nil], ["decimal", "1"]]
    end

    it "ends the front matter right before the first clause" do
      body = xml(parts, "word/document.xml").xpath("//body/p")
      index = body.index { |p| p.at_xpath("pPr/sectPr") }

      expect(body[index + 1].xpath(".//t").map(&:text).join).to eq "1. Scope"
    end

    it "omits the copyright line when the year is unknown" do
      yearless = convert(bib: bibdata.sub(%r{<from>2026</from>}, ""))

      expect(furniture(yearless, sections(yearless).first, "footer"))
        .to eq ["|{PAGE}"]
    end
  end

  describe "with the caller's wording" do
    def options
      { header: "\tE %{identifier}:%{year}",
        footer: "%{title}%[, Version %{edition}]\t%{page}",
        even_header: "E %{identifier}",
        even_footer: "%{page}\t© %{agency} – %{publisher} – %{holder}",
        cover_footer: ["\tCentred\t", "%[Draft %{edition}]"] }
    end

    def parts
      @parts ||= convert(**options)
    end

    def front
      sections(parts).first
    end

    # Header and footer of odd pages, then of even pages.
    def running_parts
      kinds = %w[header footer]
      %w[default even].flat_map do |type|
        kinds.map { |kind| furniture(parts, front, kind, type) }
      end
    end

    it "fills the placeholders from the bibdata" do
      expect(running_parts).to eq [
        ["|E X 9001:2026"], ["Doc title, Version 2|{PAGE}"], ["E X 9001"],
        ["{PAGE}|© EPL – Example Publishing Ltd – Example Holder"]
      ]
    end

    it "draws the cover footer on the first page only" do
      expect(furniture(parts, front, "footer", "first"))
        .to eq ["|Centred", "Draft 2"]
    end

    it "turns on different odd and even pages" do
      settings = xml(parts, "word/settings.xml")

      expect(settings.xpath("//evenAndOddHeaders").size).to eq 1
    end

    it "drops an optional part whose value is missing" do
      written = convert(bib: bibdata.gsub(%r{<edition.*?</edition>}, ""),
                        footer: "%{title}%[, Version %{edition}]")

      expect(furniture(written, sections(written).first, "footer"))
        .to eq ["Doc title"]
    end

    it "writes no header for an empty one" do
      written = convert(header: "")

      expect(furniture(written, sections(written).first, "header")).to eq []
    end

    it "keeps one section when the front matter is not numbered apart" do
      written = convert(front_matter_numbering: nil)

      expect(sections(written).map { |s| numbering(s) }).to eq [nil]
    end

    def last_furniture(written)
      %w[header footer].map do |kind|
        furniture(written, sections(written).last, kind)
      end
    end

    it "closes with a page that has its own footer and no header" do
      written = convert(closing_footer: "See %{identifier}.")
      expect([sections(written).size, *last_furniture(written)])
        .to eq [3, [], ["See X 9001."]]
    end

    it "rejects an unknown placeholder" do
      expect { convert(header: "%{nonsense}") }
        .to raise_error(KeyError, /nonsense/)
    end
  end

  describe "logo" do
    # A 4 x 2 pixel PNG header is all the converter reads of the size.
    def png(dir)
      path = File.join(dir, "logo.png")
      File.binwrite(path, "\x89PNG\r\n\x1A\n\x00\x00\x00\rIHDR".b +
                          [4, 2].pack("NN"))
      path
    end

    def with_logo(**options)
      Dir.mktmpdir { |dir| convert(logo: png(dir), **options) }
    end

    # Whether the drawing's image is in the package, and its size.
    def logo_drawing(parts)
      drawing = xml(parts, "word/document.xml").at_xpath("//drawing")
      image = targets(parts)[drawing.at_xpath(".//blip")["embed"]]
      [parts.key?(image), drawing.at_xpath(".//extent").to_h.values]
    end

    def body_lines(parts)
      xml(parts, "word/document.xml").xpath("//body/p").map do |p|
        p.at_xpath(".//drawing") ? "[logo]" : p.xpath(".//t").map(&:text).join
      end
    end

    it "opens the cover with the image, at the width given" do
      parts = with_logo(logo_width: 100)

      expect([body_lines(parts).first, *logo_drawing(parts)])
        .to eq ["[logo]", true, %w[1270000 635000]]
    end

    it "can draw it below the cover lines" do
      parts = with_logo(logo_position: :bottom)

      expect(body_lines(parts).each_cons(2))
        .to include ["Example Publishing Ltd", "[logo]"]
    end
  end
end
# rubocop:enable Style/FormatStringToken
