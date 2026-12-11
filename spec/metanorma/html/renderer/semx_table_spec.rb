# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A presented ISO term definition can be a table, carried in the
# <semx> slice of <fmt-definition>: its cells must reach the page.
RSpec.describe "HTML renderer table inside a semx slice" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso"><sections><terms id="t">
        <term id="e1"><preferred><expression><name>binary prefix</name></expression></preferred>
          <fmt-definition id="fd"><semx element="definition" source="d1"><p id="p1">Prefixes.</p>
            <table id="t1"><tbody><tr><td>kibi</td><td>2^10</td></tr></tbody></table>
          </semx></fmt-definition>
        </term>
      </terms></sections></metanorma>
    XML
  end

  it "renders the definition table" do
    fmt_definition = Metanorma::Iso::Document::Root.from_xml(xml)
      .then { |root| Array(root.sections.terms).first.term.first.fmt_definition }
    expect(renderer.send(:render_fmt_definition, fmt_definition))
      .to include("Prefixes.", "kibi")
  end
end
