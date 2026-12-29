# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Document::Terms::VerbalExpression do
  let(:xml) do
    <<~XML
      <verbal-definition id="_a5d3c6b8">
        <p id="_p1">formal description of a conceptual model</p>
        <source status="identical" type="authoritative"><origin bibitemid="inspirebu" type="inline" citeas="INSPIRE: D2.8.III.2"/></source>
      </verbal-definition>
    XML
  end

  it "carries a source child inside the verbal definition" do
    verbal = described_class.from_xml(xml)

    expect(verbal.paragraph.length).to eq(1)
    expect(verbal.source.length).to eq(1)
    expect(verbal.source.first.type).to eq("authoritative")
  end

  it "serializes the source after the definition paragraph" do
    verbal = described_class.from_xml(xml)
    out = verbal.to_xml

    expect(out).to include("<source")
    expect(out.index("<p")).to be < out.index("<source")
  end
end
