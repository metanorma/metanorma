# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Document::Terms::FmtDefinitionSemx do
  let(:xml) do
    <<~XML
      <semx element="definition" source="d1">
        <p id="p1">A quantity.</p>
        <table id="t1"><tbody><tr><td>kibi</td></tr></tbody></table>
        <figure id="f1"><image src="a.png"/></figure>
        <formula id="m1"><stem type="AsciiMath">x</stem></formula>
      </semx>
    XML
  end
  let(:semx) { described_class.from_xml(xml) }

  it "keeps a table in the definition" do
    expect(semx.table.map(&:id)).to eq(["t1"])
  end

  it "keeps a figure in the definition" do
    expect(semx.figure.map(&:id)).to eq(["f1"])
  end

  it "keeps a formula in the definition" do
    expect(semx.formula.map(&:id)).to eq(["m1"])
  end
end
