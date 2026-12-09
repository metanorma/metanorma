# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# TermExample#dl is a single list in Standoc and a collection in ISO; the
# renderer must accept both shapes.
RSpec.describe "HTML renderer term example definition list" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }
  let(:dl_xml) { "<dl><dt>key</dt><dd><p>meaning</p></dd></dl>" }

  [
    ["Standoc", "Metanorma::Standoc::Document::Terms::TermExample"],
    ["ISO", "Metanorma::Iso::Document::Terms::TermExample"],
  ].each do |name, klass|
    it "renders a #{name} term example with a definition list" do
      example = Object.const_get(klass)
        .from_xml("<termexample><p>text</p>#{dl_xml}</termexample>")
      html = renderer.render_term_example(example)
      expect(html).to include("key").and include("meaning")
    end
  end

  it "renders a term example without a definition list" do
    example = Metanorma::Standoc::Document::Terms::TermExample
      .from_xml("<termexample><p>text</p></termexample>")
    expect(renderer.render_term_example(example)).to include("text")
  end
end
