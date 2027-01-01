# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"

RSpec.describe Metanorma::Document::Builder do
  let(:core) { Ceradoc::CoreModel }

  def document(*children)
    core::DocumentElement.new(title: "Example", children: children)
  end

  def paragraph_text(paragraph)
    paragraph.text.join
  end

  it "builds the Standoc document root directly from the CoreModel" do
    root = described_class.build(document(core::ParagraphBlock.new(content: "Text")))

    expect(root).to be_a(Metanorma::Standoc::Document::Root)
    expect(root.type).to eq("semantic")
    expect(root.bibdata).to be_a(Relaton::Bib::ItemData)
    expect(root.bibdata.title.first.content).to eq("Example")
    clause = root.sections.clause.first
    expect(paragraph_text(clause.paragraphs.first)).to eq("Text")
  end

  it "preserves mixed inline order" do
    children = [
      core::TextContent.new(text: "A "),
      core::BoldElement.new(children: [core::TextContent.new(text: "bold ")]),
      core::TextContent.new(text: " Z"),
    ]
    root = described_class.build(document(core::ParagraphBlock.new(children: children)))
    paragraph = root.sections.clause.first.paragraphs.first

    expect(paragraph.text).to eq(["A ", " Z"])
    expect(paragraph.strong.first.text).to eq(["bold "])
  end

  it "parses AsciiDoc and resolves includes against the source directory" do
    dir = Dir.mktmpdir("model-include")
    begin
      File.write(File.join(dir, "part.adoc"), "Included paragraph.\n")
      File.write(File.join(dir, "main.adoc"), "= Example\n\n== Scope\n\ninclude::part.adoc[]\n")
      root = described_class.parse(
        File.read(File.join(dir, "main.adoc")),
        base_dir: dir,
        resolve_includes: true,
      )
      expect(paragraph_text(root.sections.clause.first.paragraphs.first))
        .to eq("Included paragraph.")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "fails closed on unsupported CoreModel content" do
    expect do
      described_class.build(document(core::PassBlock.new(content: "<raw/>")))
    end.to raise_error(Metanorma::Document::Builder::UnsupportedNode, /PassBlock/)
  end

  it "builds each stem in the notation its source declared" do
    stem_block = core::StemBlock.new(language: "asciimath", content: "x^2")
    latex_block = core::StemBlock.new(language: "latex", content: "\\frac{1}{2}")
    root = described_class.build(document(stem_block, latex_block))
    stems = root.sections.clause.first.formulas.map(&:stem)

    expect(stems.map(&:stem_type)).to eq(%w[AsciiMath LaTeX])
    expect(stems.map(&:text)).to eq([["x^2"], ["\\frac{1}{2}"]])
  end

  it "reuses the converted MathML of a repeated formula, with a model tree per occurrence" do
    first = core::StemElement.new(stem_type: "asciimath", content: "a+b")
    second = core::StemElement.new(stem_type: "asciimath", content: "a+b")
    calls = 0
    allow(Plurimath::Math).to receive(:parse).and_wrap_original do |original, *args|
      calls += 1
      original.call(*args)
    end

    root = described_class.build(
      document(core::ParagraphBlock.new(children: [first, second])),
    )
    stems = root.sections.clause.first.paragraphs.first.stem

    expect(stems.size).to eq(2)
    expect(calls).to eq(1)
    expect(stems[0].math.first).not_to equal(stems[1].math.first)
    expect(stems[0].math.first.to_xml).to eq(stems[1].math.first.to_xml)
  end

  it "reuses a cached stem MathML fragment across builds" do
    previous = ENV.delete(Metanorma::Document::StemMathCache::ENV_KEY)
    Dir.mktmpdir("stem-math-cache") do |dir|
      ENV[Metanorma::Document::StemMathCache::ENV_KEY] = dir
      stem = core::StemElement.new(stem_type: "asciimath", content: "a+b")
      first = described_class.build(document(core::ParagraphBlock.new(children: [stem])))
      second = described_class.build(document(core::ParagraphBlock.new(children: [stem])))

      expect(first.sections.clause.first.paragraphs.first.stem.first.math.first.to_xml)
        .to eq(second.sections.clause.first.paragraphs.first.stem.first.math.first.to_xml)
      expect(Dir.glob(File.join(dir, "*.mathml")).size).to eq(1)
    end
  ensure
    ENV[Metanorma::Document::StemMathCache::ENV_KEY] = previous
  end

  it "rejects a stem its notation does not parse" do
    expect do
      described_class.build(document(core::StemBlock.new(language: "latex", content: "\\frac{1}")))
    end.to raise_error(Metanorma::Document::Builder::UnsupportedNode, /LaTeX math/)
  end

  it "rejects a stem notation it does not know" do
    expect do
      described_class.build(document(core::StemBlock.new(language: "mathml", content: "<math/>")))
    end.to raise_error(Metanorma::Document::Builder::UnsupportedNode, /math notation "mathml"/)
  end
end
