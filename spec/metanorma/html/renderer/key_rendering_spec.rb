# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A <key> renders through one implementation, whether it sits in a figure
# or directly in a table cell.
RSpec.describe "HTML renderer key blocks" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }
  let(:key_xml) do
    "<key><name>Key</name><dl><dt>ZQ</dt><dd><p>Legend text</p></dd></dl></key>"
  end

  it "renders a figure key through the shared key renderer" do
    figure = Metanorma::Document::Components::AncillaryBlocks::FigureBlock
      .from_xml(%(<figure id="f"><name>Fig</name>#{key_xml}</figure>))
    allow(renderer).to receive(:render_key).and_call_original

    html = renderer.render_figure(figure)

    expect(renderer).to have_received(:render_key).once
    expect(html).to include('class="key-title"', "Legend text")
  end

  it "gives the figure and table cell key the same markup" do
    key = Metanorma::Document::Components::AncillaryBlocks::KeyElement
      .from_xml(key_xml)
    figure = Metanorma::Document::Components::AncillaryBlocks::FigureBlock
      .from_xml(%(<figure id="f"><name>Fig</name>#{key_xml}</figure>))

    expect(renderer.render_figure(figure)).to include(renderer.render_key(key))
  end
end
