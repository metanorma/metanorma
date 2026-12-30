# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder styled paragraphs" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_clause(root)
    root.sections.clause.first
  end

  it "builds an [example] styled paragraph as an example block" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [example]
      (proposal) "Machine tools".
    ADOC

    clause = first_clause(root)
    expect(clause.paragraphs).to be_nil
    example = Array(clause.examples).first
    expect(example).to be_a(Metanorma::Document::Components::AncillaryBlocks::ExampleBlock)
    expect(example.paragraphs.first.text.join).to eq("(proposal) \u201cMachine tools\u201d.")
  end

  it "builds a [quote] styled paragraph as a quote block" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [quote]
      Annex E gives recommendations.
    ADOC

    clause = first_clause(root)
    expect(clause.paragraphs).to be_nil
    quote = Array(clause.quote_blocks).first
    expect(quote).to be_a(Metanorma::Document::Components::MultiParagraph::QuoteBlock)
    expect(quote.paragraphs.first.text.join).to eq("Annex E gives recommendations.")
  end

  it "anchors a review annotation on the preceding block with a bookmark" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Reviewed text.

      [reviewer=ISO]
      ****
      * Please check.
      ****
    ADOC

    annotation = root.annotation_container.annotations.first
    paragraph = first_clause(root).paragraphs.first
    bookmark = Array(paragraph.bookmark).first
    expect(annotation.reviewer).to eq("ISO")
    expect(bookmark.id).to start_with("_")
    expect(bookmark.anchor).to eq(bookmark.id)
    expect(annotation.from).to eq(bookmark.id)
    expect(annotation.to).to eq(bookmark.id)
  end

  it "anchors a review annotation before content on the following block" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [reviewer=ISO]
      ****
      * Please check.
      ****

      Following text.
    ADOC

    annotation = root.annotation_container.annotations.first
    paragraph = first_clause(root).paragraphs.first
    bookmark = Array(paragraph.bookmark).first
    expect(bookmark.anchor).to eq(bookmark.id)
    expect(annotation.from).to eq(bookmark.id)
  end
end
