# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder svgmap and formula where" do
  def parse_source(source)
    Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
  end

  def build_source(source)
    document = parse_source(source)
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_clause(root)
    root.sections.clause.first
  end

  it "builds a svgmap object from a svgmap-role example" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[figure1]]
      .The schemas of this document
      [.svgmap]
      ====
      image::schema_diagexpg1.svg[]

      * <<express:application_context_schema>>; 1
      * <<express:other_schema>>; 2
      ====
    ADOC

    clause = first_clause(root)
    expect(Array(clause.examples)).to be_empty
    svgmap = clause.svgmaps.first
    expect(svgmap).to be_a(
      Metanorma::Document::Components::AncillaryBlocks::SvgmapElement,
    )
    expect(svgmap.id).to start_with("_")
    figure = svgmap.figure.first
    expect(figure).to be_a(
      Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
    )
    expect(figure.anchor).to eq("figure1")
    expect(figure.name.map(&:text).flatten.join)
      .to eq("The schemas of this document")
    expect(figure.image.source).to eq("schema_diagexpg1.svg")
    targets = svgmap.target
    expect(targets.map(&:href)).to eq(%w(1 2))
    expect(targets.map { |target| target.eref.bibitemid })
      .to eq(%w(express_application_context_schema express_other_schema))
    expect(svgmap.to_xml).to include('<svgmap id="')
    expect(svgmap.to_xml).to include('<target href="1">')
    expect(svgmap.to_json).to include('"figure"')
    expect(svgmap.to_json).to include('"target"')
  end

  it "keeps a svgmap example with only a figure as an svgmap" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[figure1]]
      .Diagram
      [.svgmap]
      ====
      image::x.svg[]
      ====
    ADOC

    clause = first_clause(root)
    expect(Array(clause.figures)).to be_empty
    expect(clause.svgmaps.size).to eq(1)
    expect(clause.svgmaps.first.figure.first.anchor).to eq("figure1")
  end

  it "attaches a where definition list to the preceding formula" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[eq1]]
      [stem]
      ++++
      a = b + c
      ++++

      where

      stem:[a]:: first quantity
      stem:[b]:: second quantity
      stem:[c]:: third quantity
    ADOC

    clause = first_clause(root)
    expect(Array(clause.paragraphs)).to be_empty
    expect(Array(clause.definition_lists)).to be_empty
    formula = clause.formulas.first
    expect(formula.key).to be_a(
      Metanorma::Document::Components::AncillaryBlocks::KeyElement,
    )
    expect(formula.key.dl.dt.size).to eq(3)
    expect(formula.key.dl.dd.size).to eq(3)
  end

  it "builds the where definitions from an unordered list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[eq1]]
      [stem]
      ++++
      a = b + c
      ++++

      where:

      * stem:[a] is the first quantity;
      * stem:[b] is the second quantity;
      * stem:[c] is the third quantity.
    ADOC

    clause = first_clause(root)
    expect(Array(clause.unordered_lists)).to be_empty
    expect(Array(clause.paragraphs)).to be_empty
    formula = clause.formulas.first
    expect(formula.key.dl.dt.size).to eq(3)
    expect(formula.key.dl.dd.map { |dd| dd.p.first.text.join })
      .to eq(["is the first quantity;", "is the second quantity;",
              "is the third quantity."])
  end

  it "recognizes the localized where label and splits definitions without English keywords" do
    root = build_source(<<~ADOC)
      = Example
      :language: fr

      == Clause

      [[eq1]]
      [stem]
      ++++
      a = b
      ++++

      où :

      * stem:[a] est la première variable;
      * stem:[b] est la seconde variable.
    ADOC

    clause = first_clause(root)
    expect(Array(clause.paragraphs)).to be_empty
    expect(Array(clause.unordered_lists)).to be_empty
    formula = clause.formulas.first
    expect(formula.key.dl.dt.size).to eq(2)
    expect(formula.key.dl.dd.map { |dd| dd.p.first.text.join })
      .to eq(["est la première variable;", "est la seconde variable."])
  end
end
