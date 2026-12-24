# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Document::Blocks::AmendContentBlock do
  # An amendment inserts whole blocks: without a mapping they were dropped
  # at model ingest (metanorma/metanorma#1930).
  let(:content) do
    Metanorma::Standoc::Document::Blocks::AmendBlock.from_xml(<<~XML).new_content.first
      <amend><newcontent>
        <table><name>Inserted table</name></table>
        <formula><stem type="MathML">x</stem></formula>
        <quote><p>Quoted.</p></quote>
        <sourcecode>code</sourcecode>
        <example><p>Instance.</p></example>
      </newcontent></amend>
    XML
  end

  %i[table formula quote sourcecode example].each do |name|
    it "keeps an inserted #{name}" do
      expect(content.public_send(name).length).to eq(1)
    end
  end

  it "keeps the blocks in source order" do
    expect(content.element_order.select(&:element?).map(&:name))
      .to eq(%w[table formula quote sourcecode example])
  end
end
