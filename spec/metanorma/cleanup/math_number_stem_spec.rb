# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Maths do
  let(:harness) { Object.new.extend(described_class) }

  it "marks the stem generated from a number macro as inline" do
    doc = moxml_tree(
      "<metanorma><sections><p>" \
      '<mathml-number number-format="default">145</mathml-number>' \
      "</p></sections></metanorma>",
    )
    harness.mathml_number_to_mathml(doc)

    stem = doc.at("//stem")
    expect(stem).not_to be_nil
    expect(stem["type"]).to eq("MathML")
    expect(stem["block"]).to eq("false")
    expect(stem.at("math/mn").text).to eq("145")
    expect(doc.at("//mathml-number")).to be_nil
  end

  it "keeps the number-format attribute on the generated stem" do
    doc = moxml_tree(
      "<metanorma><sections><p>" \
      '<mathml-number number-format="notation=\'e\',precision=\'4\'">245' \
      "</mathml-number></p></sections></metanorma>",
    )
    harness.mathml_number_to_mathml(doc)

    stem = doc.at("//stem")
    expect(stem["number-format"]).to eq("notation='e',precision='4'")
    expect(stem["block"]).to eq("false")
  end
end
