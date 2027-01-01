# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

# Every block's id in the document model is generated (the legacy id_attr),
# and the block's authored id becomes its `anchor`.
RSpec.describe "Metanorma::Document::Builder block anchors" do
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

  it "moves an authored example id to anchor and generates the id" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[examp1]]
      ====
      An example.
      ====
    ADOC

    example = first_clause(root).examples.first
    expect(example.anchor).to eq("examp1")
    expect(example.id).to start_with("_")
    expect(example.id).not_to eq("examp1")
  end

  it "gives a figure and its pre distinct generated ids, the figure carrying the anchor" do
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
    expect(figure.anchor).to eq("listing")
    expect(figure.id).to start_with("_")
    expect(figure.pre.id).to start_with("_")
    expect(figure.pre.id).not_to eq(figure.id)
    expect(figure.pre.anchor).to be_nil
  end

  it "gives an image and its figure distinct generated ids" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[fig1]]
      image::x.png[Alt text,width=200]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.anchor).to eq("fig1")
    expect(figure.id).to start_with("_")
    expect(figure.width).to eq("200")
    expect(figure.image.id).to start_with("_")
    expect(figure.image.id).not_to eq(figure.id)
    expect(figure.image.anchor).to be_nil
  end

  it "carries an authored list id as the list anchor" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [#list1]
      * one
      * two
    ADOC

    list = first_clause(root).unordered_lists.first
    expect(list.anchor).to eq("list1")
    expect(list.id).to start_with("_")
    expect(list.id).not_to eq("list1")
  end

  it "carries an authored paragraph id as the paragraph anchor" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [[para1]]
      Some text.
    ADOC

    paragraph = first_clause(root).paragraphs.first
    expect(paragraph.anchor).to eq("para1")
    expect(paragraph.id).to start_with("_")
    expect(paragraph.id).not_to eq("para1")
  end

  it "marks a [%unnumbered] image figure unnumbered" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [%unnumbered]
      image::img01.jpg[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.unnumbered).to be(true)
  end

  it "recovers a captioned image's [%unnumbered] block option through its title" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [%unnumbered]
      .Diagram title
      image::img01.jpg[]
    ADOC

    figure = first_clause(root).figures.first
    expect(figure.unnumbered).to be(true)
    expect(Array(figure.name).first.text.join).to eq("Diagram title")
  end

  it "recovers an included image's [%unnumbered] block option" do
    require "tmpdir"
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "part.adoc"),
                 "[%unnumbered]\nimage::img01.jpg[]\n")
      document = Metanorma::Document::Builder::Source.parse(
        "= Example\n\n== Clause\n\ninclude::part.adoc[]\n",
        format: :asciidoc, base_dir: dir, resolve_includes: true,
      )
      node = Metanorma::Document::Builder::Attributes.from_document(document)
      root = Metanorma::Document::Builder.build(document, node: node)
      figure = first_clause(root).figures.first
      expect(figure.unnumbered).to be(true)
    end
  end

  it "keeps an authored section anchor and leaves a generated id unanchored" do
    root = build_source(<<~ADOC)
      = Example

      [[authored]]
      == Authored clause

      Authored text.

      == Generated clause

      Generated text.
    ADOC

    clauses = root.sections.clause
    expect(clauses.map(&:anchor)).to eq(["authored", nil])
  end
end
