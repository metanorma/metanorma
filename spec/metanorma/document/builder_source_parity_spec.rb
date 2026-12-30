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
end
