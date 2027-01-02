# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder table cell content" do
  let(:core) { Ceradoc::CoreModel }

  def cell(style: nil, children: nil)
    core::TableCell.new(style: style, children: children || [
      core::TextContent.new(text: "Cell"),
    ])
  end

  def build_table(cell)
    table = core::Table.new(rows: [
      core::TableRow.new(cells: [cell]),
    ])
    document = core::DocumentElement.new(title: "Example", children: [table])
    Metanorma::Document::Builder.build(document)
      .sections.clause.first.tables.first
  end

  it "wraps an AsciiDoc-style cell's inline content in a paragraph" do
    built = build_table(cell(style: "asciidoc"))
    td = built.tbody.tr.first.td.first
    expect(td.p).not_to be_empty
  end

  it "keeps a plain cell's inline content direct" do
    built = build_table(cell)
    td = built.tbody.tr.first.td.first
    expect(td.p).to be_nil
  end

  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  it "puts an implicit header row in thead and leaves h| body cells in tbody" do
    header = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      h| A h| B

      h| row | val
      |===
    ADOC
    clause = header.sections.clause.first
    expect(clause.tables.first.thead.tr.length).to eq(1)
    expect(clause.tables.first.tbody.tr.length).to eq(1)

    body = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      h| A h| B
      h| row | val
      |===
    ADOC
    table = body.sections.clause.first.tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.length).to eq(2)
    expect(table.tbody.tr.first.th.first.text.join).to eq("A")
  end

  it "puts a single-line all-header first row in thead" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      h| A h| B

      | x | y
      |===
    ADOC
    table = root.sections.clause.first.tables.first
    expect(table.thead.tr.length).to eq(1)
    expect(table.thead.tr.first.th.map { |cell| cell.text.join }).to eq(
      ["A", "B"],
    )
    expect(table.tbody.tr.length).to eq(1)
  end

  it "keeps a multi-line h| first row in tbody" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="a,a"]
      |===
      h| A
      h| B

      h| row | val
      |===
    ADOC
    table = root.sections.clause.first.tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.length).to eq(2)
    expect(table.tbody.tr.first.th.map { |th| th.text.join }).to eq(%w(A B))
  end

  it "keeps a first row wrapped between cells in tbody" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2,2,1,^2,^2"]
      |===
      ^.^| Edition ^.^| Recommendation ^.^| Approval ^.^| Study Group ^.^|
      Unique ID

      ^.^| 1.0 <.<| ITU-T Z.100 ^.^| 1984-10-19 ^.^| <.<| 11.1002/1000/2222
      |===
    ADOC
    table = root.sections.clause.first.tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.length).to eq(2)
    expect(table.tbody.tr.first.td.first.text.join).to eq("Edition")
  end

  it "still wraps inline runs around a block inside an AsciiDoc cell" do
    footnote = core::FootnoteElement.new(content: "note")
    built = build_table(cell(style: "asciidoc", children: [
      core::TextContent.new(text: "Lead"),
      footnote,
    ]))
    td = built.tbody.tr.first.td.first
    expect(td.p).not_to be_nil
  end

  it "reads an inline cell of a bold asterisk run as bold asterisks" do
    built = build_table(cell(children: [
      core::TextContent.new(text: "*****"),
    ]))
    td = built.tbody.tr.first.td.first
    expect(td.to_xml).to include("<strong>*</strong>")
  end

  it "builds a source table cell of a bold asterisk run" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      | A | ***** | **B**
      |===
    ADOC
    xml = root.to_xml
    expect(xml).to include("<strong>*</strong>")
    expect(xml).not_to include("sidebar")
  end

  it "builds an asciidoc-style table cell of a bold asterisk run" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="~,a"]
      |===
      | A | *****
      |===
    ADOC
    xml = root.to_xml
    expect(xml).to include("<strong>*</strong>")
    expect(xml).not_to include("sidebar")
  end

  it "does not emit an empty paragraph for whitespace between cell blocks" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="a,a,a"]
      |===
      | A | B | C

      | X

      NOTE: one

      NOTE: two
      |===
    ADOC

    expect(root.to_xml).not_to match(%r{<p[^>]*>\s*</p>})
  end

  it "drops an incomplete trailing table row" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2"]
      |===
      | A | B
      | C | D
      | E
      |===
    ADOC
    table = root.sections.clause.first.tables.first
    expect(table.tbody.tr.length).to eq(2)
  end

  it "lays out a combined colspan.rowspan cell in the table grid" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="4"]
      |===
      ^h| A ^h| B ^h| C ^h| D

      | mimetype 3.3+| See x
      | encoding
      | schema
      | (any) | v1 | v2 | v3
      |===
    ADOC

    table = root.sections.clause.first.tables.first
    expect(table.thead.tr.length).to eq(1)
    expect(table.tbody.tr.length).to eq(4)
    first = table.tbody.tr.first.td
    expect(first.map { |td| td.text.join }).to eq(%w(mimetype See\ x))
    expect(first.last.colspan).to eq(3)
    expect(first.last.rowspan).to eq(3)
    expect(table.tbody.tr[1].td.map { |td| td.text.join })
      .to eq(["encoding"])
    expect(table.tbody.tr[2].td.map { |td| td.text.join })
      .to eq(["schema"])
    expect(table.tbody.tr[3].td.map { |td| td.text.join })
      .to eq(["(any)", "v1", "v2", "v3"])
  end

  it "does not treat a first row after a blank delimiter line as a header" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2",options="unnumbered"]
      |===

      | Correct: "`10 mm to 12 mm`" | Incorrect: "`10 to 12 mm`"

      | Correct: "`0 °C to 10 °C`" | Incorrect: "`0 to 10 °C`"
      |===
    ADOC

    table = root.sections.clause.first.tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.length).to eq(2)
    expect(table.tbody.tr.first.td.length).to eq(2)

    adjacent = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2"]
      |===
      | A | B

      | C | D
      |===
    ADOC
    adjacent_table = adjacent.sections.clause.first.tables.first
    expect(adjacent_table.thead.tr.length).to eq(1)
  end

  it "omits an empty tbody when the table has only header rows" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="4",options="unnumbered,header"]
      |===
      | Type | Length | Inside | Outside
      |===
    ADOC

    table = root.sections.clause.first.tables.first
    expect(table.thead.tr.length).to eq(1)
    expect(table.tbody).to be_nil
    expect(table.to_xml).not_to include("<tbody")
  end

  it "emits the hard line break at the end of a table cell" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="2"]
      |===
      | _IEC 60335 (all parts), Safety_ + | Reference to all parts
      | foo + | bar
      |===
    ADOC

    table = root.sections.clause.first.tables.first
    first = table.tbody.tr.first.td.first
    expect(first.to_xml).to include("<br/>")
    expect(first.to_xml).not_to include("+")
    second = table.tbody.tr[1].td.first
    expect(second.to_xml).to include("<br/>")
  end

  it "attaches a trailing cell footnote to the last list item paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      | * Only appears in the CHUID data object
      footnote:[The CHUID footnote.]
      |===
    ADOC

    cell = root.sections.clause.first.tables.first.tbody.tr.first.td.first
    expect(cell.p.to_a).to be_empty
    item = cell.ul.first.listitem.first
    paragraph = item.paragraphs.first
    expect(paragraph.fn.length).to eq(1)
    expect(paragraph.to_xml).to include("The CHUID footnote.")
  end

  it "keeps a cell text fragment beginning with = as text, not a heading" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="1"]
      |===
      a| 不適切：::: "_U_=500 V~max~"
      |===
    ADOC

    cell = root.sections.clause.first.tables.first.tbody.tr.first.td.first
    expect(cell.to_xml).to include("=500")
    expect(cell.to_xml).to include("<em>U</em>")
    expect(cell.to_xml).not_to include("fmt-title")
  end

  it "builds admonitions inside an asciidoc table cell" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="~,~,a",options="header,autowidth"]
      |===
      h| Key h| Type h| Description

      | *PrintArea*
      | name
      a| Description.

      TIP: Helpful tip.

      CAUTION: Take care.
      |===
    ADOC

    cell = root.sections.clause.first.tables.first.tbody.tr.first.td.last
    expect(cell.note).to be_nil
    expect(cell.admonition.length).to eq(2)
    expect(cell.admonition.map(&:type)).to eq(%w(tip caution))
    expect(cell.admonition.first.paragraphs.first.text.join)
      .to eq("Helpful tip.")
    expect(cell.to_xml).to include('<admonition id="_')
    expect(cell.to_xml).to include('type="caution"')
  end

  it "keeps the three-argument flavor table cell hook contract" do
    builder_class = Class.new(Metanorma::Document::Builder) do
      def table_cell_content(cell_model, cell, path)
        super
      end
    end
    cells = [true, false].map do |header|
      core::TableCell.new(style: "asciidoc", header: header, children: [
        core::TextContent.new(text: "One\n\nTwo"),
      ])
    end
    table = core::Table.new(rows: [core::TableRow.new(cells: cells)])
    document = core::DocumentElement.new(title: "Example",
                                         children: [table])

    root = builder_class.new(Metanorma::Standoc::Document::Root)
      .build(document)
    row = root.sections.clause.first.tables.first.tbody.tr.first
    # A header cell's content stays inline; a body cell keeps its blocks.
    expect(row.th.first.p).to be_nil
    expect(row.th.first.text.join).to include("One")
    expect(row.td.first.p).not_to be_empty
  end

  it "keeps a list-like line after a hard line break in the paragraph" do
    cell = core::TableCell.new(children: [
      core::TextContent.new(text: "NOTES: 1. First note."),
      core::HardLineBreakElement.new,
      core::TextContent.new(text: "2. Second note."),
      core::HardLineBreakElement.new,
      core::TextContent.new(
        text: "3. In the event of 4 digits not providing sufficient " \
              "numbers, a\n5th digit may be added at the end.",
      ),
    ])
    td = build_table(cell).tbody.tr.first.td.first
    expect(Array(td.ol)).to be_empty
    expect(Array(td.ul)).to be_empty
    expect(td.to_xml).to include("<br")
    expect(td.text.join).to include(
      "3. In the event of 4 digits not providing sufficient numbers",
    )
  end

  it "keeps a list-like continuation line after a hard break in the source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="1"]
      |===
      | NOTES: 1. \\* The scale bands may be varied to suit regional needs. +
      2. The blocks of numbers listed above include numbers already in use. +
      3. In the event of 4 digits not providing sufficient INT numbers for a region, a
      5th digit may be added at the unit end of the existing allocated 4 digit numbers.
      Alphabetical prefixes or suffixes should not be used.
      |===
    ADOC

    td = root.sections.clause.first.tables.first.tbody.tr.first.td.first
    expect(Array(td.ol)).to be_empty
    expect(td.text.join).to include("3. In the event of 4 digits")
  end

  it "expands markup nested in an emphasis element of a cell" do
    cell = core::TableCell.new(style: "asciidoc", children: [
      core::TextContent.new(text: "("),
      core::ItalicElement.new(
        content: "Optional; meaningful only if *Cap* is " \
                 "span:pdf-keyword[true]",
      ),
      core::TextContent.new(
        text: ") values span:requirement[shall] be required.",
      ),
    ])
    td = build_table(cell).tbody.tr.first.td.first
    xml = td.to_xml
    expect(xml).to include("<strong>Cap</strong>")
    expect(xml).to include('<span class="pdf-keyword">true</span>')
    expect(xml).to include('<span class="requirement">shall</span>')
  end

  it "parses nested markup in a multiline asciidoc cell" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="1a"]
      |===
      a| (_Optional; meaningful only if *Cap* is span:pdf-keyword[true]; PDF 1.7_) An array that span:requirement[shall] be used.

      Default value: `[ 0.0 0.0 ]`.
      |===
    ADOC

    td = root.sections.clause.first.tables.first.tbody.tr.first.td.first
    xml = td.to_xml
    expect(xml).to include("<strong>Cap</strong>")
    expect(xml).to include('<span class="pdf-keyword">true</span>')
    expect(xml).to include('<span class="requirement">shall</span>')
  end
end
