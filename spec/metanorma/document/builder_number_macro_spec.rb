# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder number macros" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def stems(xml)
    moxml_tree(xml).xpath("//xmlns:stem")
  end

  def mn_props(stem)
    mn = stem.at(".//*[local-name()='mn']")
    [mn.text, mn["data-metanorma-numberformat"]]
  end

  it "expands a number macro into an inline MathML stem" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Measure number:145[] here.
    ADOC
    stem = stems(root.to_xml).first

    expect(stem["type"]).to eq("MathML")
    expect(stem["block"]).to eq("false")
    expect(mn_props(stem)).to eq(["145", "notation='basic'"])
  end

  it "canonicalises the macro target to positional decimal" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      number:0x1F[] number:0b101[] number:1.2300e1[] number:+145[]
    ADOC
    pairs = stems(root.to_xml).map { |stem| mn_props(stem) }

    expect(pairs.map(&:first)).to eq(%w(31 5 12.300 145))
    expect(pairs.last.last).to eq("number_sign='plus'")
  end

  it "leaves a number macro in a code span literal" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      Write `number:145[]` in prose.
    ADOC

    expect(stems(root.to_xml)).to be_empty
    expect(root.to_xml).to include("number:145[]")
  end

  it "expands a number macro inside a table cell" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      |===
      | Value | number:145[precision=4]
      |===
    ADOC
    pairs = stems(root.to_xml).map { |stem| mn_props(stem) }

    expect(pairs).to eq([["145", "precision='4'"]])
  end

  it "resolves document number-presentation defaults and profiles" do
    root = build_source(<<~ADOC)
      = Document title
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :number-presentation: notation=e,,exponent_sign=plus,precision=4
      :number-presentation-profile-3: notation=scientific,exponent_sign=nil,decimal=",",e=" "
      :number-presentation-profile-x: notation=engineering,precision=4,times=',',e=""

      == Clause

      number:145[]
      number:245[profile=3]
      number:345[profile=x]
      number:445[profile=x,precision=5]
      number:545[profile=x,precision=5,digit_count=10,precision=nil]
      number:645[precision=5,digit_count=10,exponent_sign=nil]
    ADOC
    pairs = stems(root.to_xml).map { |stem| mn_props(stem) }

    expect(pairs).to eq([
      ["145", "notation='e',exponent_sign='plus',precision='4'"],
      ["245", "notation='scientific',precision='4',decimal=',',e=' '"],
      ["345", "notation='engineering',exponent_sign='plus',precision='4',times=',',e=''"],
      ["445", "notation='engineering',exponent_sign='plus',precision='5',times=',',e=''"],
      ["545", "notation='engineering',exponent_sign='plus',times=',',e='',digit_count='10'"],
      ["645", "notation='e',precision='5',digit_count='10'"],
    ])
  end
end
