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
end
