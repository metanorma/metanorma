# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder nested examples" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  it "builds an example nested inside an example in a list" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      . A statement that replaces earlier documents.
      +
      ====
      Outer example.

      * symbols have been harmonized;
      * determination of dry film thickness has been added;

      […]
      ====

      . The relationship of the document to other documents.
      +
      --
      [example]
      Nested example inside the list.
      --
    ADOC

    clause = root.sections.clause.first
    list = clause.ordered_lists.first
    expect(list).to be_a(Metanorma::Document::Components::Lists::OrderedList)
    outer = list.listitem.first.example.first
    expect(outer).to be_a(Metanorma::Document::Components::AncillaryBlocks::ExampleBlock)
    inner = outer.example.first
    expect(inner).to be_a(Metanorma::Document::Components::AncillaryBlocks::ExampleBlock)
    expect(inner.ol.first.listitem.first.paragraphs.first.text.join)
      .to include("The relationship of the document to other documents.")

    xml = root.to_xml
    expect(xml.scan("<example").size).to be >= 2
    expect(xml.index("Outer example.")).to be < xml.index("The relationship of the document")
  end

  it "serializes an example attached as the example child of an example" do
    klasses = Metanorma::Document::Components::AncillaryBlocks
    outer = klasses::ExampleBlock.new(id: "_outer")
    inner = klasses::ExampleBlock.new(id: "_inner")
    Metanorma::Document::OrderedChildren.attach(outer, "example", inner)

    xml = outer.to_xml
    expect(xml).to include("<example id=\"_outer\">")
    expect(xml).to include("<example id=\"_inner\"/>")
    expect(xml.index("<example id=\"_outer\">"))
      .to be < xml.index("<example id=\"_inner\"")
    expect(outer.example).to eq([inner])
  end
end
