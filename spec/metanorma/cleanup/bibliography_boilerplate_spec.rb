# frozen_string_literal: true

require "spec_helper"

RSpec.describe "bibliography boilerplate blocks" do
  it "unwraps a boilerplate note under a bibliography into its content" do
    harness = Object.new.extend(Metanorma::Standoc::Boilerplate)
    doc = moxml_tree(
      "<metanorma><bibliography><references>" \
      '<note type="boilerplate"><title>Note</title>' \
      "<p>The PDF Association provides no-cost editions.</p>" \
      "</note></references></bibliography></metanorma>",
    )

    harness.unwrap_boilerplate_clauses(doc, "//bibliography")

    expect(doc.xpath("//note[@type='boilerplate']")).to be_empty
    expect(doc.at("//bibliography//references/p").text)
      .to include("The PDF Association provides")
  end

  it "builds a non-normative bibliography boilerplate as a paragraph" do
    source = <<~ADOC
      = Document title
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:

      == Clause

      Text.

      [bibliography,normative=false]
      == Bibliography

      [.boilerplate]
      --
      The PDF Association provides https://pdfa.org/sponsored-standards/[sponsored editions of many ISO standards] for no-cost.
      --
    ADOC
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    root = Metanorma::Document::Builder.build(document, node: node)
    doc = moxml_tree(root.to_xml)

    expect(doc.xpath("//xmlns:note[@type='boilerplate']")).to be_empty
    expect(doc.xpath("//xmlns:p").map(&:text))
      .to include(a_string_including("The PDF Association provides"))
  end
end
