# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder lists" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_list(root, kind)
    clause = root.sections.clause.first
    kind == :ol ? clause.ordered_lists.first : clause.unordered_lists.first
  end

  it "leaves an unstyled ordered list without a type" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      . one
      . two
    ADOC

    list = first_list(root, :ol)
    expect(list.type).to be_nil
    expect(list.class_attr).to be_nil
  end

  it "carries a declared ordered-list style as the legacy type" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [loweralpha]
      . one
      . two
    ADOC

    expect(first_list(root, :ol).type).to eq("alphabet")
  end

  it "carries a role shorthand as the list class" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [.steps]
      . one
      . two
    ADOC

    list = first_list(root, :ol)
    expect(list.type).to be_nil
    expect(list.class_attr).to eq("steps")
  end

  it "restores a hard line break inside a list item" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * first line +
      second line
    ADOC

    paragraph = first_list(root, :ul).listitem.first.paragraphs.first
    expect(paragraph.text).to eq(["first line", " second line"])
    expect(paragraph.br.size).to eq(1)
  end

  it "restores several hard line breaks in one list item without shifting the text" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * No cell changer +
      Reference cell contains pure acetonitrile. +
      Temperature was controlled.
    ADOC

    paragraph = first_list(root, :ul).listitem.first.paragraphs.first
    expect(paragraph.br.size).to eq(2)
    expect(paragraph.text.join).to eq(
      "No cell changer Reference cell contains pure acetonitrile. Temperature was controlled.",
    )
  end

  it "restores a hard line break after an inline macro in a list item" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * The mole is called the ((Avogadro number)). +
      The amount of substance is a measure.
    ADOC

    list = first_list(root, :ul)
    paragraph = list.listitem.first.paragraphs.first
    expect(paragraph.br.size).to eq(1)
    expect(paragraph.text.join).to eq(
      "The mole is called the Avogadro number. The amount of substance is a measure."
    )
  end

  it "keeps the space after a hard line break in a paragraph" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A paragraph +
      next line.
    ADOC

    paragraph = root.sections.clause.first.paragraphs.first
    expect(paragraph.text).to eq(["A paragraph", " next line."])
    expect(paragraph.br.size).to eq(1)
  end

  it "keeps a continuation image as a figure and the next item as a sibling" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * first item
      +
      paragraph
      +
      .Image caption
      image::images/x.png[width="200"]
      +
      * second item
    ADOC

    list = first_list(root, :ul)
    expect(list.listitem.size).to eq(2)
    first = list.listitem.first
    expect(first.paragraphs.map { |p| p.text.join }).to eq(
      ["first item", "paragraph"]
    )
    figure = first.figure.first
    expect(Metanorma::Document::PlainText.call(Array(figure.name).first))
      .to eq("Image caption")
    expect(list.listitem.last.paragraphs.first.text.join)
      .to eq("second item")
  end

  it "nests a deeper-marker list under the last item of the list before it" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * decides the proposal, provided that

      .. a 2/3 majority votes in favour, and
      .. at least five bodies participate actively,

      and allocates the secretariat, or

      * assigns the work to an existing committee.
    ADOC

    clause = root.sections.clause.first
    expect(clause.ordered_lists).to be_nil
    expect(clause.unordered_lists.size).to eq(2)
    nested = clause.unordered_lists.first.listitem.first.ordered_lists.first
    expect(nested.listitem.size).to eq(2)
    expect(nested.listitem.map { |item| item.paragraphs.first.text.join })
      .to eq(["a 2/3 majority votes in favour, and",
              "at least five bodies participate actively,"])
  end

  it "keeps a styled deeper list after a blank line as a sibling list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      * decides the proposal, provided that

      [upperalpha]
      .. a 2/3 majority votes in favour
      .. at least five bodies participate actively
    ADOC

    clause = root.sections.clause.first
    expect(clause.unordered_lists.first.listitem.first.ordered_lists).to be_nil
    sibling = clause.ordered_lists.first
    expect(sibling.type).to eq("alphabet_upper")
    expect(sibling.listitem.size).to eq(2)
  end

  it "keeps sequential lettered ordered list items as siblings" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      a. first
      b. second
      c. third
    ADOC

    list = first_list(root, :ol)
    expect(list.listitem.size).to eq(3)
    expect(list.listitem.map { |item| item.paragraphs.first.text.join })
      .to eq(%w[first second third])
    expect(list.listitem.flat_map { |item| Array(item.ordered_lists) }).to be_empty
  end

  it "keeps sequential numeric ordered list items as siblings" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      1. first
      2. second
      3. third
    ADOC

    expect(first_list(root, :ol).listitem.size).to eq(3)
  end

  it "types a lettered ordered list from its authored marker" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      a. first
      b. second
    ADOC

    expect(first_list(root, :ol).type).to eq("alphabet")
  end

  it "types an uppercase lettered ordered list as alphabet_upper" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A. first
      B. second
    ADOC

    expect(first_list(root, :ol).type).to eq("alphabet_upper")
  end

  it "types a roman ordered list from its authored marker" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      i) first
      ii) second
    ADOC

    expect(first_list(root, :ol).type).to eq("roman")
  end

  it "attaches the blocks of a `+` continuation after a list whose continuation context the parser lost" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      a. *Latitude/Longitude.*
      +
      Precision of positions:
      +
      [cols="65%,35%"]
      |===
      | A | B
      |===
      +
      * one
      * two
      +
      See B-131.
      b. *Bearing.*
      +
      More text.
    ADOC

    clause = root.sections.clause.first
    expect(Array(clause.paragraphs).map { |p| p.text.join.strip }).not_to include("+")
    expect(Array(clause.tables).size).to eq(0)
    list = first_list(root, :ol)
    expect(list.listitem.size).to eq(2)
    first = list.listitem.first
    expect(Array(first.paragraphs).map { |p| Metanorma::Document::PlainText.call(p) })
      .to include("Precision of positions:")
    expect(Array(first.table).size).to eq(1)
    bullets = Array(first.unordered_lists).first
    expect(bullets.listitem.size).to eq(2)
    expect(Array(bullets.listitem.last.paragraphs).map { |p| p.text.join })
      .to include("See B-131.")
    last = list.listitem.last
    expect(Array(last.paragraphs).map { |p| Metanorma::Document::PlainText.call(p) })
      .to include("Bearing.", "More text.")
  end
end
