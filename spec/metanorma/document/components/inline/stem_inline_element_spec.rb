# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Components::Inline::StemInlineElement do
  it "writes back math written as the stem's own text" do
    stem = described_class.from_xml('<stem type="AsciiMath">x+1</stem>')

    expect(stem.to_xml).to eq('<stem type="AsciiMath">x+1</stem>')
  end

  it "keeps the stem text of a paragraph on to_xml" do
    xml = Metanorma::Document::Components::Paragraphs::ParagraphBlock
      .from_xml('<p id="p">a <stem type="AsciiMath">x+1</stem> b</p>').to_xml

    expect(xml).to include('<stem type="AsciiMath">x+1</stem>')
  end

  it "still writes a MathML stem's children in order" do
    src = '<stem type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML">' \
          "<mi>y</mi></math><asciimath>y</asciimath></stem>"

    reparsed = described_class.from_xml(described_class.from_xml(src).to_xml)

    expect(reparsed.math.size).to eq(1)
    expect(reparsed.asciimath.map(&:text)).to eq(["y"])
    expect(Array(reparsed.text).join.strip).to eq("")
  end

  # Text walkers treat a mixed element's children as runs, which would add
  # the math source a second time beside the rendered fmt-stem.
  it "gives text walkers no runs for the math children" do
    runs = []
    described_class
      .from_xml('<stem type="AsciiMath"><asciimath>x</asciimath></stem>')
      .each_mixed_content { |child| runs << child }

    expect(runs).to be_empty
  end
end
