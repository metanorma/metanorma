# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder typed index terms" do
  let(:core) { Ceradoc::CoreModel }

  def paragraph_with(inline)
    core::ParagraphBlock.new(children: [
      core::TextContent.new(text: "The "),
      inline,
      core::TextContent.new(text: " is defined."),
    ])
  end

  def build_paragraph(inline)
    document = core::DocumentElement.new(title: "Example", children: [
      paragraph_with(inline),
    ])
    Metanorma::Document::Builder.build(document)
      .sections.clause.first.paragraphs.first
  end

  it "builds a concealed index term from a typed CoreModel inline" do
    inline = core::InlineElement.new(
      format_type: "index-concealed",
      content: "Planck constant",
      children: [core::TextContent.new(text: "Planck constant")],
    )
    paragraph = build_paragraph(inline)
    expect(paragraph.index.size).to eq(1)
    expect(paragraph.index.first.primary.to_xml).to include("Planck constant")
    expect(paragraph.text.join).not_to include("Planck constant")
  end

  it "builds a visible index term with the term text in the paragraph" do
    inline = core::InlineElement.new(
      format_type: "index-visible",
      content: "relativity",
      children: [core::TextContent.new(text: "relativity")],
    )
    paragraph = build_paragraph(inline)
    expect(paragraph.index.size).to eq(1)
    expect(paragraph.text.join).to include("relativity")
    expect(paragraph.index.first.primary.to_xml).to include("relativity")
  end

  it "attaches the range target to an index-range term" do
    inline = core::InlineElement.new(
      format_type: "index-range",
      content: "International System of Units (SI)",
      target: "si_3",
      children: [core::TextContent.new(text: "International System of Units (SI)")],
    )
    paragraph = build_paragraph(inline)
    expect(paragraph.index.size).to eq(1)
    expect(paragraph.index.first.to).to eq("si_3")
  end

  it "splits a comma-separated term into primary and secondary entries" do
    inline = core::InlineElement.new(
      format_type: "index-concealed",
      content: "types,Object definition",
      children: [core::TextContent.new(text: "types,Object definition")],
    )
    index = build_paragraph(inline).index.first

    expect(index.primary.to_xml).to include("types")
    expect(index.primary.to_xml).not_to include("Object definition")
    expect(index.secondary.to_xml).to include("Object definition")
  end

  it "builds an index:see macro as an index cross-reference" do
    inline = core::InlineElement.new(
      format_type: "index",
      content: 'convolution,"probability distributions, convolving"',
      target: "see",
    )
    paragraph = build_paragraph(inline)
    xref = paragraph.index_xref.first

    expect(xref.also).to eq("false")
    expect(xref.primary.to_xml).to include("convolution")
    expect(xref.target.to_xml)
      .to include("probability distributions, convolving")
    expect(Array(paragraph.index)).to be_empty
  end

  it "keeps the term hierarchy of an index:see-also cross-reference" do
    inline = core::InlineElement.new(
      format_type: "index",
      content: "primary,secondary,target term",
      target: "see-also",
    )
    xref = build_paragraph(inline).index_xref.first

    expect(xref.also).to eq("true")
    expect(xref.primary.to_xml).to include("primary")
    expect(xref.secondary.to_xml).to include("secondary")
    expect(xref.target.to_xml).to include("target term")
  end
end
