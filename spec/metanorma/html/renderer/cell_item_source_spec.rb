# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A source attribution (<fmt-source>) also stands inside a table cell
# (a table footer citing where the table comes from) or a list item;
# its citation must reach the page there too.
RSpec.describe "HTML renderer source attribution in a cell or list item" do
  def source
    <<~XML
      <fmt-source>(Source: <semx element="source" source="s1"><origin bibitemid="b1" type="inline" citeas="Rules of Work" id="o1"/><semx element="origin" source="o1"><fmt-xref type="inline" target="b1">Rules of Work Annex 7</fmt-xref></semx></semx>)</fmt-source>
    XML
  end

  def render_block(klass, xml)
    Metanorma::Html::StandardRenderer.new.render(klass.from_xml(xml))
  end

  it "renders the source in a table cell" do
    html = render_block(
      Metanorma::Document::Components::Tables::TableBlock,
      %(<table id="t1"><tbody><tr><td id="d1">Cell</td></tr></tbody>\
        <tfoot><tr><td id="d2">#{source}</td></tr></tfoot></table>),
    )
    expect(html).to include("Rules of Work Annex 7")
  end

  it "renders the source in a list item" do
    html = render_block(
      Metanorma::Document::Components::Lists::UnorderedList,
      %(<ul id="u1"><li id="l1"><p id="p1">Item.</p>#{source}</li></ul>),
    )
    expect(html).to include("Item.", "Rules of Work Annex 7")
  end
end
