# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder literal blocks" do
  let(:core) { Ceradoc::CoreModel }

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

  def build_cell_table(cell)
    table = core::Table.new(rows: [core::TableRow.new(cells: [cell])])
    document = core::DocumentElement.new(title: "Example", children: [table])
    first_clause(Metanorma::Document::Builder.build(document)).tables.first
  end

  it "wraps a literal block in a figure carrying its title as name" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[listing]]
      .Listing Title
      ....
      literal text
      ....
    ADOC

    figure = first_clause(root).figures.first
    expect(figure).to be_a(Metanorma::Document::Components::AncillaryBlocks::FigureBlock)
    expect(figure.anchor).to eq("listing")
    expect(Metanorma::Document::PlainText.call(Array(figure.name).first)).to eq("Listing Title")
    expect(figure.pre.content).to eq("literal text")
    expect(first_clause(root).literal_blocks).to be_nil
  end

  it "wraps an untitled literal block in a figure without a name" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      ....
      literal text
      ....
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.name).to be_nil
    expect(figure.pre.content).to eq("literal text")
  end

  it "turns an example holding only a literal block into a figure" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[curveparam1]]
      .Curve Parameters Listing
      ====
      ....
      p = FFFFFFFE
      ....
      ====
    ADOC

    clause = first_clause(root)
    expect(Array(clause.examples)).to be_empty
    figure = clause.figures.first
    expect(figure.anchor).to eq("curveparam1")
    expect(Metanorma::Document::PlainText.call(Array(figure.name).first)).to eq("Curve Parameters Listing")
    expect(figure.pre.content).to eq("p = FFFFFFFE")
    expect(Array(figure.figure)).to be_empty
  end

  it "keeps an example that holds a paragraph beside its figure" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [example]
      ====
      Explanation text.

      ....
      p = FFFFFFFE
      ....
      ====
    ADOC

    clause = first_clause(root)
    expect(clause.examples.length).to eq(1)
    expect(clause.examples.first.paragraphs.first.text.join).to eq("Explanation text.")
    expect(clause.examples.first.figure.first.pre.content).to eq("p = FFFFFFFE")
  end

  it "keeps an untitled literal block inside a table cell as a bare pre" do
    cell = core::TableCell.new(style: "asciidoc", children: [
      core::LiteralBlock.new(content: "cell literal"),
    ])
    built = build_cell_table(cell).tbody.tr.first.td.first

    expect(Array(built.figure)).to be_empty
    expect(built.literal_blocks.length).to eq(1)
    expect(built.literal_blocks.first.content).to eq("cell literal")
  end

  it "wraps a titled literal block inside a table cell in a figure" do
    cell = core::TableCell.new(style: "asciidoc", children: [
      core::LiteralBlock.new(title: "Cell listing", content: "cell literal"),
    ])
    built = build_cell_table(cell).tbody.tr.first.td.first

    expect(Array(built.literal_blocks)).to be_empty
    figure = built.figure.first
    expect(Metanorma::Document::PlainText.call(Array(figure.name).first)).to eq("Cell listing")
    expect(figure.pre.content).to eq("cell literal")
  end

  it "omits the title of a note as its name" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Guidance Title

      [NOTE]
      ====
      The note body.
      ====
    ADOC

    note = first_clause(root).notes.first
    expect(note.name).to be_nil
    expect(note.to_xml).not_to include("<name")
  end

  it "merges a list directly after a paragraph into the paragraph text" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [NOTE]
      ====
      The report distinguishes two types:
      * one way;
      * round trip.
      ====
    ADOC

    note = first_clause(root).notes.first
    expect(note.content.size).to eq(1)
    expect(note.content.first.text.join)
      .to eq("The report distinguishes two types: * one way; * round trip.")
    expect(note.ul).to be_nil
  end
end
