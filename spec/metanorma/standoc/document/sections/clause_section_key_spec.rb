# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# A key written directly in a clause was dropped: the clause model had no
# key attribute.
RSpec.describe Metanorma::Standoc::Document::Sections::ClauseSection do
  let(:section) do
    described_class.from_xml(<<~XML)
      <clause id="c1"><title>Symbols</title>
      <p>before</p>
      <key><dl><dt>AC</dt><dd><p>alternating current</p></dd></dl></key>
      <p>after</p></clause>
    XML
  end

  it "reads the key" do
    expect(section.key.size).to eq 1
  end

  it "keeps the text of the key's list" do
    expect(section.to_xml).to include("alternating current")
  end

  it "keeps the key in its place among the blocks" do
    kinds = section.blocks.map { |b| b.class.name.split("::").last }

    expect(kinds).to eq %w[ParagraphBlock KeyElement ParagraphBlock]
  end
end
