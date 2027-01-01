# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder typed CoreModel nodes" do
  let(:core) { Ceradoc::CoreModel }

  def build_paragraph(children)
    paragraph = core::ParagraphBlock.new(children: children)
    document = core::DocumentElement.new(title: "Example", children: [paragraph])
    Metanorma::Document::Builder.build(document)
      .sections.clause.first.paragraphs.first
  end

  it "maps an inline anchor to a bookmark" do
    anchor = core::InlineElement.new(format_type: "anchor", target: "mark",
                                     content: "")
    paragraph = build_paragraph([
      core::TextContent.new(text: "See "),
      anchor,
      core::TextContent.new(text: " here."),
    ])
    bookmark = paragraph.bookmark.first
    expect(bookmark).to be_a(Metanorma::Document::Components::IdElements::Bookmark)
    expect(bookmark.anchor).to eq("mark")
  end

  it "maps reference args of a cross reference to display text" do
    xref = core::CrossReferenceElement.new(
      target: "iso19101",
      reference_args: [core::ReferenceArg.new(name: "clause", value: "4.1")],
    )
    paragraph = build_paragraph([xref])
    xref_model = paragraph.xref.first
    expect(xref_model.target).to eq("iso19101")
    expect(xref_model.display_text.to_xml).to include("clause=4.1")
  end

  it "trims the whitespace around a cross reference target" do
    xref = core::CrossReferenceElement.new(target: " ref12 ", content: "")
    paragraph = build_paragraph([xref])
    expect(paragraph.xref.first.target).to eq("ref12")
  end

  it "maps block paragraph attributes onto the document paragraph" do
    paragraph = core::ParagraphBlock.new(
      element_attributes: [
        core::ElementAttribute.new(name: "align", value: "center"),
      ],
      children: [core::TextContent.new(text: "Centered")],
    )
    document = core::DocumentElement.new(title: "Example",
                                         children: [paragraph])
    built = Metanorma::Document::Builder.build(document)
      .sections.clause.first.paragraphs.first
    expect(built.alignment).to eq("center")
  end

  it "maps a title's typed inline children" do
    section = core::SectionElement.new(
      id: "_s1",
      level: 1,
      title: "AnyFeature (from ISO 19109)",
      title_children: [
        core::TextContent.new(text: "AnyFeature (from "),
        core::CrossReferenceElement.new(target: "iso19109",
                                        content: "ISO 19109"),
        core::TextContent.new(text: ")"),
      ],
    )
    document = core::DocumentElement.new(title: "Example",
                                         children: [section])
    clause = Metanorma::Document::Builder.build(document).sections.clause.first
    expect(clause.title.to_xml).to include("AnyFeature")
    expect(clause.title.to_xml).to include("xref")
  end

  it "maps a page_break block semantic type to a pagebreak" do
    page_break = core::Block.new(block_semantic_type: "page_break")
    document = core::DocumentElement.new(title: "Example",
                                         children: [page_break])
    clause = Metanorma::Document::Builder.build(document).sections.clause.first
    expect(clause.to_xml).to include("pagebreak")
  end
end
