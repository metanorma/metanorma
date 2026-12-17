# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# An IEEE amendment quotes the reference entries it changes inside the
# references section; unmapped, they never reached the renderers.
RSpec.describe "StandardReferencesSection quote (legacy location)" do # rubocop:disable RSpec/DescribeClass
  let(:xml) do
    <<~XML
      <references normative="true"><p>Change the following reference:</p>
      <quote><p>IEEE Std 802.21, replaced by this amendment.</p></quote>
      <p>Insert the following.</p></references>
    XML
  end

  let(:section) do
    Metanorma::Standoc::Document::Sections::StandardReferencesSection
      .from_xml(xml)
  end

  it "keeps quoted entries in their place among the paragraphs" do
    expect(section.element_order.map(&:name) - ["text"]).to eq(%w[p quote p])
  end

  it "keeps the quoted text in order" do
    expect(section.to_xml).to match(/Change the.*802\.21.*Insert the/m)
  end

  it "reads a floating title's inline content" do
    title = Metanorma::Standoc::Document::Sections::FloatingTitle.from_xml(
      '<floating-title depth="3">Annex <em>files</em></floating-title>',
    )

    expect(title.to_xml).to include("Annex <em>files</em>")
  end
end
