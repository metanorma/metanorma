# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder source recoveries" do
  def source_core(source)
    Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
  end

  def build_source(source)
    document = source_core(source)
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  it "builds a sidebar block as a review annotation" do
    root = build_source(<<~ADOC)
      = Example

      ****
      Internal note.
      ****

      == Scope

      Scope text.
    ADOC

    annotation = root.annotation_container.annotations.first
    expect(annotation).not_to be_nil
    expect(annotation.reviewer).to eq("(Unknown)")
    expect(annotation.type).to eq("review")
    expect(annotation.to_xml).to include("Internal note.")
  end

  it "keeps a pass:[...] inline passthrough text in the paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Scope

      The URL pass:[https://example.com] is here.
    ADOC

    paragraph = root.sections.clause.first.paragraphs.first
    expect(paragraph.text.join).to include("https://example.com")
  end

  it "recovers bibliography entries Ceradoc parses as a definition list" do
    core = source_core(<<~ADOC)
      = Example

      [bibliography]
      == Normative references

      [NOTE,type=boilerplate]
      --
      This clause of
      --

      * [[[ref_a,Ref A]]]urn:a:::

      * [[[ref_b,Ref B]]]__Addition:__
      urn:b:::_Title_
    ADOC

    section = Array(core.children).find do |child|
      child.respond_to?(:title) && child.title.to_s == "Normative references"
    end
    entries = Array(section.children).select do |child|
      child.is_a?(Ceradoc::CoreModel::BibliographyEntry)
    end

    expect(entries.map(&:anchor_name)).to eq(%w[ref_a ref_b])
    expect(entries.first.ref_text).to eq("urn:a:::")
    expect(entries.last.ref_text).to include("urn:b:::")
    expect(entries.last.ref_text).to include("__Addition:__")
  end

  it "recovers bibliography entries whose bullet was parsed as emphasis" do
    core = source_core(<<~ADOC)
      = Example

      [bibliography]
      == Bibliography

      * [[[ref_a,1]]], ISO 1, Title.

      NOTE: An annotation.

      * [[[ref_b,2]]], _International vocabulary_, second edition, 1993, footnoteblock:[fb2]* International Organization.

      NOTE: A note.

      * [[[ref_c,3]]], ISO 3, Title.
    ADOC
    bibliography = Array(core.children).find do |child|
      child.is_a?(Ceradoc::CoreModel::Bibliography)
    end
    expect(bibliography).not_to be_nil
    entries = Array(bibliography.entries)
    expect(entries.map(&:anchor_name)).to eq(%w[ref_a ref_b ref_c])
    expect(entries[1].ref_text).to include("International vocabulary")
  end

  it "keeps the sections after a layout page break and table" do
    core = source_core(<<~ADOC)
      = Example

      == First

      [%landscape]
      <<<

      .Table title
      |===
      | cell
      |===

      [%portrait]
      <<<

      == Second

      Text.
    ADOC
    sections = Array(core.children).select do |child|
      child.is_a?(Ceradoc::CoreModel::SectionElement)
    end
    expect(sections.map(&:title)).to eq(%w[First Second])
  end
end
