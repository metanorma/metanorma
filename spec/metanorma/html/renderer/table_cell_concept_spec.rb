# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A term cited in a table cell arrives as <concept> plus its rendered
# <fmt-concept>. The cell model did not read fmt-concept, so the cell
# printed "Check how the  records it" with the term missing.
RSpec.describe "HTML renderer table cell concept" do
  def cell_text
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    cell = <<~XML.delete("\n")
      <td id="cell-concept">Check how the <concept id="c1"><refterm>auditor</refterm>
      <renderterm>auditor</renderterm><xref target="term-auditor"/></concept>
      <fmt-concept><semx element="concept" source="c1"><em>auditor</em></semx></fmt-concept>
       records it</td>
    XML
    xml = File.read(fixture).sub(%r{<td\b[^>]*>.*?</td>}m, cell)
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    Nokogiri::HTML(html).css("td").map { |td| td.text.gsub(/\s+/, " ") }
      .find { |text| text.start_with?("Check how") }
  end

  it "keeps the rendered term in the cell" do
    expect(cell_text).to eq("Check how the auditor records it")
  end
end
