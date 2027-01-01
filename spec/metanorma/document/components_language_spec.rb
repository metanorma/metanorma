# frozen_string_literal: true

require "spec_helper"
require "metanorma/document"

RSpec.describe Metanorma::Document::Components do
  describe Metanorma::Document::Components::AncillaryBlocks::FigureBlock do
    subject(:figures) do
      [chinese, english].map { |model| described_class.from_xml(model.to_xml) }
    end

    let(:chinese) do
      described_class.from_xml(<<~XML)
        <figure>
          <name language="zh">尺寸</name>
          <fmt-name language="zh">图 1 尺寸</fmt-name>
          <note language="zh"><p>单位为毫米。</p></note>
        </figure>
      XML
    end

    let(:english) do
      described_class.from_xml(<<~XML)
        <figure>
          <name language="en">Dimensions</name>
          <fmt-name language="en">Figure 1 Dimensions</fmt-name>
          <note language="en"><p>Dimensions in millimetres.</p></note>
        </figure>
      XML
    end

    it "round-trips the languages of both original and formatted captions" do
      expect(figures.map { |f| [f.name.language, f.fmt_name.language] })
        .to eq([%w[zh zh], %w[en en]])
    end

    it "keeps note languages without assigning them to untagged paragraphs" do
      notes = figures.map { |figure| figure.note.first }
      expect(notes.map { |note| [note.language, note.content.first.language] })
        .to eq([["zh", nil], ["en", nil]])
    end
  end

  describe Metanorma::Document::Components::Paragraphs::ParagraphBlock do
    let(:paragraph) do
      described_class.from_xml(<<~XML)
        <p>Dimensions<fn reference="1" language="zh"><p language="en">Width</p></fn>
        尺寸<fn reference="2" language="en"><p language="zh">宽度</p></fn></p>
      XML
    end

    it "round-trips footnote and paragraph languages independently" do
      footnotes = described_class.from_xml(paragraph.to_xml).fn
      expect(footnotes.map { |fn| [fn.language, fn.p.first.language] })
        .to eq([%w[zh en], %w[en zh]])
    end
  end
end
