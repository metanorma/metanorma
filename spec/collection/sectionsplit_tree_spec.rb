require_relative "../spec_helper"

# The section trees stay on the Moxml facade, the node type the renderer's
# own passes and the isodoc presentation functions are written against.
# Wrapping them back onto the default adapter's native nodes loses the
# facade's Nokogiri-parity API (next=, NodeSet#-): metanorma 3.6.15 to
# 3.6.17 raised NoMethodError inside the split pool on the first section
# page, the pool discarded the job, and every sectionsplit document
# rendered without its section pages.
RSpec.describe Metanorma::Collection::Sectionsplit do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    <<~XML
      <standard-document xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata><title>T</title></bibdata>
        <preface>
          <foreword id="f" displayorder="1"><fmt-title>Foreword</fmt-title></foreword>
        </preface>
      </standard-document>
    XML
  end
  let(:doc) { Moxml.parse(xml, strict: false) }
  # Sectionsplit only needs `ns` from its converter for these tree
  # operations: the real namespace-prefix helper the processors use.
  let(:split) { described_class.new(isodoc: Metanorma::Utils) }
  let(:anchor) { doc.at(ns("//bibdata")) }

  def ns(xpath)
    Metanorma::Utils.ns(xpath)
  end

  def chunks
    doc.xpath(ns("//preface/*"))
  end

  describe "#sectionfile_insert" do
    it "inserts the parent wrapper right after the anchor" do
      split.sectionfile_insert(anchor, chunks, "preface")
      expect(anchor.next_element.name).to eq("preface")
    end

    it "copies the chunks under the wrapper" do
      split.sectionfile_insert(anchor, chunks, "preface")
      expect(anchor.next_element.xpath(ns(".//foreword")).size).to eq(1)
    end

    it "leaves the source chunks in place" do
      split.sectionfile_insert(anchor, chunks, "preface")
      original = anchor.next_element.next_element
      expect(original.xpath(ns("./foreword")).size).to eq(1)
    end

    it "inserts the chunks directly after the anchor when no parent is given" do
      split.sectionfile_insert(anchor, chunks, nil)
      expect(anchor.next_element.name).to eq("foreword")
    end
  end

  # A job that raises must fail the split: the pool drops a task's
  # exception silently, so an unreported failure ships a sectionsplit
  # document whose section pages were never produced. A document with
  # neither metanorma-extension nor bibdata has no anchor to insert the
  # section after, which makes the section job raise.
  describe "#sectionsplit1" do
    let(:headless) do
      Moxml.parse(
        '<standard-document xmlns="https://www.metanorma.org/ns/standoc">' \
        '<preface><foreword id="f" displayorder="1"/></preface>' \
        "</standard-document>", strict: false
      )
    end
    let(:split) { described_class.new(isodoc: Metanorma::Utils, base: "doc.xml") }

    it "fails the split when a section job raises" do
      expect do
        split.sectionsplit1(headless, headless.dup, headless.dup, 0)
      end.to raise_error(NoMethodError)
    end
  end
end
