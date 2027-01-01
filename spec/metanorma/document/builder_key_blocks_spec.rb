# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder key blocks" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def parse_source(source)
    Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
  end

  def first_clause(root)
    root.sections.clause.first
  end

  it "attaches a [%key] definition list to the preceding figure" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      image::image.png[]

      [%key]
      1:: funnel
      2:: collection boxes
    ADOC

    clause = first_clause(root)
    expect(clause.definition_lists).to be_nil
    figure = clause.figures.first
    expect(figure.key).to be_a(Metanorma::Document::Components::AncillaryBlocks::KeyElement)
    expect(figure.key.dl.dt.map { |dt| dt.content.first })
      .to eq(%w(1 2))
  end

  it "attaches a [%key] paragraph to the preceding figure" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      image::image.png[]

      [%key]
      Paragraphs (containing requirements) and notes to the figure
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.key.p.map { |para| para.text.join })
      .to eq(["Paragraphs (containing requirements) and notes to the figure"])
  end

  it "renders a [%key] definition list inside a note as its definition list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [NOTE]
      --
      Values are derived as follows:

      [%key]
      1:: funnel
      2:: collection boxes
      --
    ADOC

    note = first_clause(root).notes.first
    expect(note.to_xml).not_to include("<key")
    expect(note.dl.dt.map { |dt| dt.content.first }).to eq(%w(1 2))
  end

  it "renders a [%key] paragraph inside a note as a paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [NOTE]
      --
      Key context:

      [%key]
      Paragraphs (containing requirements) and notes to the figure
      --
    ADOC

    note = first_clause(root).notes.first
    expect(note.to_xml).not_to include("<key")
    expect(note.content.map { |para| para.text.join })
      .to include("Paragraphs (containing requirements) and notes to the figure")
  end

  it "puts the bookmark of a trailing change-clause annotation in its own paragraph" do
    root = build_source(<<~ADOC)
      = Example

      [change=add]
      == Clause

      Replace the text.

      [quote]
      New text.

      [reviewer=ISO]
      ****
      * Check the new text.
      ****
    ADOC

    clause = first_clause(root)
    expect(clause.paragraphs.size).to eq(2)
    trailing = clause.paragraphs.last
    bookmark = Array(trailing.bookmark).first
    annotation = root.annotation_container.annotations.first
    expect(bookmark.anchor).to eq(annotation.from)
    quote = Array(clause.quote_blocks).first
    expect(Array(quote.paragraphs.first.bookmark)).to be_empty
  end

  it "anchors a review annotation opening the preamble in the foreword title" do
    core = parse_source(<<~ADOC)
      = Example

      [reviewer=ISO]
      ****
      * Check the foreword.
      ****

      Foreword text.

      == Clause

      Body.
    ADOC

    reviewer = core.children.find do |node|
      node.is_a?(Ceradoc::CoreModel::ReviewerBlock)
    end
    expect(reviewer.attr("from")).to start_with("_")
    paragraph = core.children.find do |node|
      node.is_a?(Ceradoc::CoreModel::ParagraphBlock)
    end
    anchors = (paragraph.children || []).select do |child|
      child.is_a?(Ceradoc::CoreModel::InlineElement) &&
        child.resolve_format_type == "anchor"
    end
    expect(anchors).to be_empty
  end
end
