# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder AsciiDoc source parity" do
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

  it "moves the where definition list into the formula key" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [stem]
      ++++
      x = 1
      ++++
      where

      w:: mass
    ADOC

    formula = first_clause(root).formulas.first
    expect(formula.key).not_to be_nil
    expect(formula.key.dl.dt.map(&:content)).to eq([["w"]])
    expect(formula.key.dl.dd.map { |dd| dd.p.map(&:text) })
      .to eq([[["mass"]]])
    expect(first_clause(root).paragraphs).to be_nil
  end

  it "restores source callouts as callout references and annotations" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[samplecode]]
      .Sample Code
      ====
      [source,ruby]
      ----
      puts 1 <1>
      ----
      <1> This is an annotation
      ====
    ADOC

    example = first_clause(root).examples.first
    code = example.sourcecode.first
    expect(code.lang).to eq("ruby")
    expect(code.body.callout.size).to eq(1)
    expect(code.callout_annotations.size).to eq(1)
    expect(code.callout_annotations.first.p.first.text)
      .to eq(["This is an annotation"])
  end

  it "builds quote attribution and citation source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [quote, ISO, "ISO7301,clause 1"]
      ____
      Quoted text.
      ____
    ADOC

    quote = first_clause(root).quote_blocks.first
    expect(quote.author.text).to eq("ISO")
    expect(quote.source.bibitemid).to eq("ISO7301")
    expect(quote.source.type).to eq("inline")
    expect(quote.source.locality_stack.first.locality.first.type).to eq("clause")
    expect(quote.source.locality_stack.first.locality.first.reference_from)
      .to eq("1")
    expect(quote.to_xml).to include(%(<source type="inline" bibitemid="ISO7301">))
  end

  it "keeps explicit link text that differs from the target" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See https://www.iso.org/members.html[www.iso.org/members.html].
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include(
      ">www.iso.org/members.html</link>",
    )
  end

  it "omits the colgroup for widthless column specifications" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="<,^,^,^,^",headerrows=2]
      |===
      |A |B |C |D |E
      |1 |2 |3 |4 |5
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.colgroup).to be_nil
    expect(table.to_xml).not_to include("<colgroup")
  end

  it "applies table header rows, footer rows and column alignments" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="<,^",headerrows=1,options="footer"]
      |===
      | Head A | Head B
      | Left | Center
      | Left 2 | Center 2
      | Foot A | Foot B
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.thead.tr.size).to eq(1)
    expect(table.tbody.tr.size).to eq(2)
    expect(table.tfoot.tr.size).to eq(1)
    body_row = table.tbody.tr.first
    expect(body_row.td.map(&:align)).to eq(%w[left center])
  end

  it "preserves whitespace at the edges of mtext as non-breaking spaces" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Equation stem:[ii(S) = k " ln " ii Omega].
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.to_xml).to include("<mtext>\u00a0ln\u00a0</mtext>")
  end

  it "gives columns the AsciiDoc percentages, alignment and cell style" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="3a,22a"]
      |===
      | Name | Definition
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.colgroup.col.map(&:width)).to eq(%w[12% 88%])
    cell = table.tbody.tr.first.td.first
    expect(cell.align).to eq("left")
    expect(cell.p).not_to be_empty
  end

  it "does not treat a multi-line first row as an implicit header row" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [cols="1a,1a,2a"]
      |===
      h| Name 2+| First line +
      second line

      * one
      * two
      h| Row 2+| Value
      |===
    ADOC

    table = first_clause(root).tables.first
    expect(table.thead).to be_nil
    expect(table.tbody.tr.size).to eq(2)
    expect(table.tbody.tr.first.th.first.text).to eq(["Name"])
    expect(table.tbody.tr.first.td.first.p.first.br.size).to eq(1)
  end

  it "collapses a hard line break before CJK without a space" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Paragraph +
      基準地域メッシュ
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text).to eq(["Paragraph", "基準地域メッシュ"])
    expect(paragraph.br.size).to eq(1)
  end

  it "keeps the line indentation after a hard line break" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Paragraph +
        indented line
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text).to eq(["Paragraph", "   indented line"])
    expect(paragraph.br.size).to eq(1)
  end

  it "trims the display text of a cross reference" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<target,  spaced display >>.

      [[target]]
      === Target
    ADOC

    xref = first_clause(root).paragraphs.first.xref.first
    expect(xref.display_text.text.join).to eq("spaced display")
  end

  it "renders a bare e-mail address as an empty mailto link" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      E-mail: copyright@pdfa.org
    ADOC

    paragraph = first_clause(root).paragraphs.first
    link = paragraph.link.first
    expect(link.target).to eq("mailto:copyright@pdfa.org")
    expect(Array(link.content)).to be_empty
    expect(paragraph.text).to eq(["E-mail: "])
  end

  it "renders inline markup in a table name" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Explicit *Metadata* usage
      |===
      |A |B
      |===
    ADOC

    name = first_clause(root).tables.first.name
    expect(name.to_xml).to include("<strong>Metadata</strong>")
  end

  it "keeps a differently-marked nested list nested" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * Metadata for associated files should be located in the
      specification dictionary or - for embedded file streams
      - in the respective embedded file stream dictionary.
    ADOC

    list = first_clause(root).unordered_lists.first
    expect(list.listitem.size).to eq(1)
    expect(list.listitem.first.unordered_lists).not_to be_empty
  end

  it "applies block options from the attribute line before an image" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Figure title
      [figure%unnumbered]
      image::figure.png[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.unnumbered).to eq(true)
  end

  it "normalizes a relative image target against imagesdir" do
    root = build_source(<<~ADOC)
      = Example
      :imagesdir: images

      == Clause

      image::../_plantuml_images/a.svg[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.image.source).to eq("_plantuml_images/a.svg")
  end

  it "keeps a curly apostrophe in a block caption" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Exemples d’unités
      |===
      | a
      |===
    ADOC

    expect(root.to_xml).to include("Exemples d’unités")
  end

  it "anchors a single-line note on the note element" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Text.

      [[note4]]
      NOTE: Anchored note.
    ADOC

    xml = root.to_xml
    expect(xml).to match(/<note[^>]*anchor="note4"/)
    expect(xml).not_to match(/<p[^>]*anchor="note4"/)
  end

  it "restores example and note paragraph styles in nested containers" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      --
      [example]
      Open block example.

      * item
      +
      [example]
      List example.

      [cols="1"]
      |===
      a|
      [NOTE]
      Table note.
      |===
      --
    ADOC

    xml = root.to_xml
    expect(xml.scan("<example").size).to eq(2)
    expect(xml.scan("<note").size).to eq(1)
    expect(xml).to include("Open block example.")
    expect(xml).to include("List example.")
    expect(xml).to include("Table note.")
  end

  it "renders smart-quoted backticks as curly quotes without monospace" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      The word "`shall`" and "`Technical Specification`" are terms.
    ADOC

    xml = root.to_xml
    expect(xml).to include("“shall”")
    expect(xml).to include("“Technical Specification”")
    expect(xml).not_to include("<tt>")
  end

  it "renders smart-quoted backticks as curly quotes after punctuation and in tables" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A note ("`Note # to entry`") follows.

      |===
      | *Reynolds number* | "`Reynolds`" is a proper noun.
      |===
    ADOC

    xml = root.to_xml
    expect(xml).to include("(“Note # to entry”)")
    expect(xml).to include("“Reynolds” is a proper noun.")
    expect(xml).not_to include("<tt>")
  end

  it "renders smart-quoted backticks around inline markup without monospace" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Write "`from stem:[63 %] to stem:[67 %]`" to express a range.
    ADOC

    xml = root.to_xml
    expect(xml).to include("Write “from ")
    expect(xml).to include("” to express a range.")
    expect(xml).not_to include("<tt>")
  end

  it "keeps a standalone bracketed ellipsis as a paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      ====
      […]
      ====
    ADOC

    expect(root.to_xml).to include("[…]")
  end

  it "applies typographic replacements inside smart-quoted backticks" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      "`the methods provide further information on...`".
    ADOC

    expect(root.to_xml).to include("on…\u200b")
  end

  it "splits an aligned paragraph from a preceding nbsp paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      ====
      &nbsp;
      [align=center]
      *Annex A* +
      (informative)
      ====
    ADOC

    xml = root.to_xml
    expect(xml).not_to include("[align=center]")
    expect(xml).to include('align="center"')
  end

  it "slugifies the unresolved term identifier in the concept error" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      term:[International Standards,International Standard].
    ADOC

    xml = root.to_xml
    expect(xml).to include(
      "not resolved via ID <tt>International-Standards</tt>",
    )
  end

  it "keeps an example style when inline markup differs from the source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [example]
      Write "`from stem:[63 %] to stem:[67 %]`" to express a range.
    ADOC

    clause = first_clause(root)
    expect(clause.examples.size).to eq(1)
    expect(clause.examples.first.paragraphs.first.to_xml).to include("from")
  end

  it "keeps an example style when stem markup differs from the source" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * Item.
      +
      [example]
      stem:[23456] &nbsp; &nbsp; stem:[2345] but the year 2011
    ADOC

    xml = root.to_xml
    expect(xml.scan("<example").size).to eq(1)
    expect(xml).to include("year 2011")
  end

  it "leaves a bare cross reference without display text" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<target>>.

      [[target]]
      === Target
    ADOC

    xref = first_clause(root).paragraphs.first.xref.first
    expect(xref.display_text).to be_nil
  end

  it "keeps the authored display text of a namespaced internal reference" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See <<express:action_schema.action_directive,action_directive>>.
    ADOC

    eref = first_clause(root).paragraphs.first.eref.first
    expect(eref.bibitemid).to eq("express_action_schema.action_directive")
    expect(eref.display_text.text.join).to eq("action_directive")
  end

  it "joins CJK source lines without inserting a space" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      最初の行。
      次の行。
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.text.join).to eq("最初の行。次の行。")
  end

  it "recovers header attributes declared before a comment line" do
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC,
      = Example
      :title-main-en: Example title
      // parked note
      :language: en

      == Clause

      Text.
    ADOC
      format: :asciidoc, resolve_includes: false,
    )
    attributes = Metanorma::Document::Builder::Attributes.from_document(document)
    expect(attributes.attr("title-main-en")).to eq("Example title")
    expect(attributes.attr("language")).to eq("en")
  end
end
