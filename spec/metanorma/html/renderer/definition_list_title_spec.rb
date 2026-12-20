# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A definition list can carry a title (<fmt-name>, e.g. "Symbols and
# abbreviations"); ordered and unordered lists printed theirs, the
# definition list dropped it.
RSpec.describe "HTML renderer definition list title" do
  def render_block(xml)
    Metanorma::Html::StandardRenderer.new.render(
      Metanorma::Document::Components::Lists::DefinitionList.from_xml(xml),
    )
  end

  it "prints the title ahead of the terms" do
    html = render_block(
      %(<dl id="d1"><fmt-name id="n1">Symbols and abbreviations</fmt-name>\
        <dt id="t1">K</dt><dd id="a1"><p id="a1p">Kelvin</p></dd></dl>),
    )
    expect(html).to include("Symbols and abbreviations", "Kelvin")
    expect(html.index("Symbols and abbreviations")).to be < html.index("Kelvin")
  end
end
