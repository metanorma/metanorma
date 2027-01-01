# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Definition list terms" do
  it "keeps the id a cross-reference targets on the term" do
    list = Metanorma::Document::Components::Lists::DefinitionList.from_xml(<<~XML)
      <dl id="_list"><dt id="def-depth">Depth</dt><dd><p>One.</p></dd>
        <dt>Height</dt><dd><p>Two.</p></dd></dl>
    XML
    page = Nokogiri::HTML.fragment(
      Metanorma::Html::StandardRenderer.new.render_definition_list(list),
    )

    expect(page.css("dt").map { |dt| dt["id"] }).to eq(["def-depth", nil])
  end
end
