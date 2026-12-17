# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# A definitions clause written with a key lost its whole list of symbols.
RSpec.describe "DefinitionSection key (legacy location)" do # rubocop:disable RSpec/DescribeClass
  let(:section) do
    Metanorma::Standoc::Document::Sections::DefinitionSection.from_xml(<<~XML)
      <definitions><title>Abbreviations</title>
      <key><dl><dt>AC</dt><dd><p>alternating current</p></dd></dl></key></definitions>
    XML
  end

  it "reads the key of a definitions clause" do
    expect(section.to_xml).to include("alternating current")
  end
end
