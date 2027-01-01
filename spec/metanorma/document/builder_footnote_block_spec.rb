# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder footnote blocks" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def xml_root(source)
    moxml_tree(build_source(source).to_xml)
  end

  it "resolves a footnoteblock macro to the anchored note content" do
    doc = xml_root(<<~ADOC)
      = Example

      == Clause

      Text with a footnoteblock:[ext_fn_id1] reference.

      [[ext_fn_id1]]
      NOTE: A long note with *markup*.
    ADOC
    fn = doc.xpath("//xmlns:fn").first

    expect(fn).not_to be_nil
    expect(fn["reference"]).to eq("1")
    expect(fn.at("./xmlns:p").text).to include("A long note with markup.")
    expect(doc.xpath("//xmlns:note")).to be_empty
    expect(doc.root.to_xml).not_to include("footnoteblock:")
  end

  it "carries every paragraph of a multi-paragraph anchored note" do
    doc = xml_root(<<~ADOC)
      = Example

      == Clause

      Text with a footnoteblock:[long_note] reference.

      [[long_note]]
      [NOTE]
      ====
      First paragraph of the note.

      Second paragraph of the note.
      ====
    ADOC
    fn = doc.xpath("//xmlns:fn").first
    paragraphs = fn.xpath("./xmlns:p").map(&:text)

    expect(paragraphs.size).to eq(2)
    expect(paragraphs.first).to include("First paragraph of the note.")
    expect(paragraphs.last).to include("Second paragraph of the note.")
    expect(doc.xpath("//xmlns:note")).to be_empty
  end

  it "letters a footnoteblock footnote inside a table" do
    doc = xml_root(<<~ADOC)
      = Example

      == Clause

      |===
      | Cell with footnoteblock:[tbl_note] note. | Other cell
      |===

      [[tbl_note]]
      NOTE: Table footnote content.
    ADOC
    fn = doc.xpath("//xmlns:fn").first

    expect(fn).not_to be_nil
    expect(fn["reference"]).to eq("a")
    expect(fn.at("./xmlns:p").text).to include("Table footnote content.")
    expect(doc.xpath("//xmlns:note")).to be_empty
  end

  it "marks an unresolved footnoteblock target as an error" do
    doc = xml_root(<<~ADOC)
      = Example

      == Clause

      Text with a footnoteblock:[missing] reference.
    ADOC
    fn = doc.xpath("//xmlns:fn").first

    expect(fn).not_to be_nil
    expect(fn.at("./xmlns:p").text).to eq("[ERROR]")
    expect(doc.root.to_xml).not_to include("footnoteblock:")
  end
end
