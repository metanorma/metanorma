# frozen_string_literal: true

require_relative "../../../../spec_helper"

RSpec.describe Metanorma::Document::Components::Inline::XrefElement do
  describe "serialization" do
    it "writes display text as a display-text child element" do
      display = Metanorma::Document::Components::Inline::DisplayTextElement.new
      Metanorma::Document::OrderedChildren.attach_text(display, "The scope")
      xref = described_class.new(target: "sec-1", display_text: display)

      xml = xref.to_xml

      expect(xml).to include('<xref target="sec-1">')
      expect(xml).to include("<display-text>The scope</display-text>")
      expect(xml).not_to include(">The scope</xref>")
    end

    it "writes a plain cross reference without a type attribute" do
      xml = described_class.new(target: "sec-1").to_xml

      expect(xml).to include('target="sec-1"')
      expect(xml).not_to include("type=")
      expect(xml).not_to include("display-text")
    end
  end

  describe "built from the CoreModel" do
    let(:core) { Ceradoc::CoreModel }

    def built_paragraph(*children)
      document = core::DocumentElement.new(
        title: "Example",
        children: [core::ParagraphBlock.new(children: children)],
      )
      Metanorma::Document::Builder.build(document)
        .sections.clause.first.paragraphs.first
    end

    it "attaches the xref display text as a display-text element" do
      paragraph = built_paragraph(
        core::TextContent.new(text: "See "),
        core::CrossReferenceElement.new(target: "sec-1", content: "the scope"),
      )
      xref = paragraph.xref.first

      expect(xref.target).to eq("sec-1")
      expect(xref.type).to be_nil
      expect(xref.display_text.text.join).to eq("the scope")
      expect(paragraph.to_xml).to include(
        "<display-text>the scope</display-text>",
      )
    end

    it "leaves a plain xref without display text or a type" do
      paragraph = built_paragraph(
        core::CrossReferenceElement.new(target: "sec-1", content: "sec-1"),
      )
      xref = paragraph.xref.first

      expect(xref.target).to eq("sec-1")
      expect(xref.type).to be_nil
      expect(xref.display_text).to be_nil
      expect(xref.to_xml).not_to include("type=")
    end
  end
end
