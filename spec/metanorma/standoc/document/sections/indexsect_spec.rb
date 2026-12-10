# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Document::Root do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <indexsect id="idx">
          <title>Index</title>
          <ul><li><p>alpha, 1.1</p></li><li><p>beta, 2.3</p></li></ul>
        </indexsect>
      </metanorma>
    XML
  end
  let(:indexsect) { described_class.from_xml(xml).indexsect }

  it "keeps the index title" do
    expect(indexsect.title.text).to eq(["Index"])
  end

  it "keeps the index entries" do
    entries = indexsect.unordered_lists.first.listitem
    expect(entries.map { |li| li.paragraphs.first.text.join }).to eq(["alpha, 1.1", "beta, 2.3"])
  end
end
