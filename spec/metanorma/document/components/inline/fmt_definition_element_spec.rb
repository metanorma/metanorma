# frozen_string_literal: true

require "spec_helper"
require "metanorma/document"

RSpec.describe Metanorma::Document::Components::Inline::FmtDefinitionElement do
  it "keeps the paragraphs of a definition" do
    xml = <<~XML
      <fmt-definition id="d"><p><strong>code set</strong>: See the other term.</p></fmt-definition>
    XML

    expect(described_class.from_xml(xml).p.size).to eq(1)
  end
end
