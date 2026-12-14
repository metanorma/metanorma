# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A requirement's presented table quotes its description in a <semx>
# slice, which can carry examples and notes besides paragraphs and
# lists: their text must reach the page.
RSpec.describe "HTML renderer example and note inside a semx slice" do
  def render_table(xml)
    table = Metanorma::Document::Components::Tables::TableBlock.from_xml(xml)
    Metanorma::Html::StandardRenderer.new.render(table)
  end

  it "renders the example and the note" do
    html = render_table(<<~XML)
      <table id="t1"><tbody><tr><th>Statement</th><td>
        <semx element="description" source="d1">
          <p id="p1">Give every measured value a unit.</p>
          <example id="ex1"><fmt-name>EXAMPLE</fmt-name>
            <p id="p2">A width of 12 m.</p></example>
          <note id="n1"><fmt-name>NOTE</fmt-name>
            <p id="p3">Units follow the code list.</p></note>
        </semx>
      </td></tr></tbody></table>
    XML
    expect(html).to include("Give every measured value a unit.",
                            "A width of 12 m.", "Units follow the code list.")
  end
end
