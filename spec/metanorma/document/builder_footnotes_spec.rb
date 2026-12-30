# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder footnote numbering" do
  let(:core) { Ceradoc::CoreModel }

  def footnote(text)
    core::FootnoteElement.new(content: text)
  end

  def footnoted_paragraph(text)
    core::ParagraphBlock.new(children: [
      core::TextContent.new(text: "Text "),
      footnote(text),
    ])
  end

  def footnoted_cell(text)
    core::TableCell.new(children: [
      core::TextContent.new(text: "Cell "),
      footnote(text),
    ])
  end

  def table(*rows)
    core::Table.new(rows: rows.map do |cells|
      core::TableRow.new(cells: cells)
    end)
  end

  def build(*children)
    document = core::DocumentElement.new(title: "Example", children: children)
    Metanorma::Document::Builder.build(document)
  end

  def table_refs(table)
    table.tbody.tr.flat_map(&:td).flat_map do |td|
      Array(td.fn).map(&:reference)
    end
  end

  it "numbers document footnotes in order and deduplicates by content" do
    root = build(
      footnoted_paragraph("First note"),
      footnoted_paragraph("First note"),
      footnoted_paragraph("Second note"),
    )
    references = root.sections.clause.first.paragraphs.flat_map do |paragraph|
      Array(paragraph.fn).map(&:reference)
    end

    expect(references).to eq(%w[1 1 2])
  end

  it "letters table footnotes per table and deduplicates by content" do
    root = build(
      table(
        [footnoted_cell("A note"), footnoted_cell("A note")],
        [footnoted_cell("Another note")],
      ),
      table([footnoted_cell("Fresh note")]),
    )
    references = root.sections.clause.first.tables.map { |t| table_refs(t) }

    expect(references).to eq([%w[a a b], ["a"]])
  end

  it "keeps table footnotes out of the document-wide number sequence" do
    root = build(
      footnoted_paragraph("Doc note"),
      table([footnoted_cell("Table note")]),
      footnoted_paragraph("Another doc note"),
    )
    clause = root.sections.clause.first
    paragraph_refs = clause.paragraphs.map { |p| p.fn.first.reference }

    expect(paragraph_refs).to eq(%w[1 2])
    expect(table_refs(clause.tables.first)).to eq(["a"])
  end

  it "drops the whitespace before an inline footnote" do
    root = build(footnoted_paragraph("Note"))
    paragraph = root.sections.clause.first.paragraphs.first
    expect(paragraph.text).to eq(["Text"])
    expect(paragraph.fn.first.reference).to eq("1")
  end

  it "drops the whitespace before an inline footnote in a table cell" do
    root = build(table([footnoted_cell("Cell note")]))
    cell = root.sections.clause.first.tables.first.tbody.tr.first.td.first
    expect(cell.text).to eq(["Cell"])
    expect(cell.fn.first.reference).to eq("a")
  end
end
