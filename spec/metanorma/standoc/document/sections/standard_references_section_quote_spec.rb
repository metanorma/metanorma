# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# An IEEE amendment quotes the reference entries it changes inside the
# references section; unmapped, they never reached the renderers.
RSpec.describe Metanorma::Standoc::Document::Sections::
  StandardReferencesSection do
  let(:section) do
    described_class.from_xml(<<~XML)
      <references normative="true"><p>Change the following reference:</p>
      <quote><p>IEEE Std 802.21, replaced by this amendment.</p></quote>
      <p>Insert the following.</p></references>
    XML
  end

  it "keeps a quote between the sentences that introduce it" do
    expect(section.element_order.map(&:name) - ["text"]).to eq(%w[p quote p])
  end

  it "keeps the quoted entry's text" do
    expect(section.to_xml).to match(/Change the.*802\.21.*Insert the/m)
  end
end
