# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder image titleattr" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_figure(root)
    root.sections.clause.first.figures.first
  end

  it "maps a block-attribute titleattr to the image title, keeping the caption" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [titleattr="Title Attribute"]
      .Caption
      image::logo.png[alt="Alt text"]
    ADOC
    figure = first_figure(root)

    expect(figure.image.title).to eq("Title Attribute")
    expect(figure.image.alt).to eq("Alt text")
    expect(Metanorma::Document::PlainText.call(Array(figure.name).first))
      .to eq("Caption")
    image = moxml_tree(root.to_xml).at("//*[local-name()='image']")
    expect(image["title"]).to eq("Title Attribute")
  end

  it "maps an inline image macro titleattr to the image title" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      See image:icon.png[alt="Icon",titleattr="Inline Title"] here.
    ADOC
    image = moxml_tree(root.to_xml)
      .at("//*[local-name()='p']/*[local-name()='image']")

    expect(image["title"]).to eq("Inline Title")
    expect(image["alt"]).to eq("Icon")
  end

  it "maps a macro named titleattr to the image title" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      image::logo.png[alt="Alt text",titleattr="Macro Title"]
    ADOC
    figure = first_figure(root)

    expect(figure.image.title).to eq("Macro Title")
    expect(figure.image.alt).to eq("Alt text")
  end

  it "leaves the image title unset without titleattr" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      .Caption
      image::logo.png[alt="Alt text"]
    ADOC
    figure = first_figure(root)

    expect(figure.image.title).to be_nil
    expect(figure.image.alt).to eq("Alt text")
  end
end
