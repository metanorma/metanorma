# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A term note may hold a table, figure or formula: its text must reach
# the HTML.
RSpec.describe "HTML renderer term note blocks" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }
  let(:table_xml) do
    '<table id="t1"><tbody><tr><td>kibi</td><td>2^10</td></tr></tbody></table>'
  end

  it "renders a table inside a term note" do
    note = Metanorma::Iso::Document::Terms::TermNote
      .from_xml(%(<termnote id="n"><p>See the table.</p>#{table_xml}</termnote>))
    expect(renderer.render_term_note(note)).to include("See the table.", "kibi")
  end
end
