# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A presentation <fmt-stem> replaces only the <stem> its <semx> names;
# other formulas in the same paragraph must stay visible.
RSpec.describe "HTML renderer stem and fmt-stem pairs" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }

  def stem(id, name)
    %(<stem type="MathML" id="#{id}"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>#{name}</mi></math></stem>)
  end

  def fmt_stem(source, name)
    %(<fmt-stem type="MathML"><semx element="stem" source="#{source}"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>#{name}</mi></math></semx></fmt-stem>)
  end

  def render(inner)
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock
      .from_xml("<p>#{inner}</p>")
    renderer.render_paragraph(para)
  end

  def count(html, name)
    html.scan("<mi>#{name}</mi>").size
  end

  it "wraps rendered math in an overflow-scroll wrapper" do
    html = render("#{stem('a', 'AA')}#{fmt_stem('a', 'AA')}")
    expect(html).to include('<span class="math-container"><span class="math-scroll">')
  end

  it "keeps a stem that has no formatted counterpart" do
    html = render("#{stem('a', 'AA')}#{stem('b', 'BB')}#{fmt_stem('a', 'AA')}")
    expect([count(html, "AA"), count(html, "BB")]).to eq([1, 1])
  end

  it "renders each matched formula exactly once" do
    html = render("#{stem('a', 'AA')}#{stem('b', 'BB')}" \
                  "#{fmt_stem('a', 'AA')}#{fmt_stem('b', 'BB')}")
    expect([count(html, "AA"), count(html, "BB")]).to eq([1, 1])
  end

  it "keeps the semantic stem when its matching formatted one is empty" do
    html = render("#{stem('a', 'AA')}" \
                  '<fmt-stem type="MathML"><semx element="stem" source="a"/></fmt-stem>')
    expect(count(html, "AA")).to eq(1)
  end

  it "keeps the semantic stem when the matching MathML is empty" do
    html = render("#{stem('a', 'AA')}" \
                  '<fmt-stem type="MathML"><semx element="stem" source="a">' \
                  '<math xmlns="http://www.w3.org/1998/Math/MathML"/></semx></fmt-stem>')
    expect(count(html, "AA")).to eq(1)
  end

  it "uses populated asciimath when the matching MathML is empty" do
    html = render("#{stem('a', 'AA')}" \
                  '<fmt-stem type="MathML"><semx element="stem" source="a">' \
                  '<math xmlns="http://www.w3.org/1998/Math/MathML"/>' \
                  "<asciimath>x^2</asciimath></semx></fmt-stem>")
    expect(html).to include("x^2")
    expect(count(html, "AA")).to eq(0)
  end

  it "keeps the semantic stem when the matching asciimath is empty" do
    html = render("#{stem('a', 'AA')}" \
                  '<fmt-stem type="MathML"><semx element="stem" source="a">' \
                  "<asciimath></asciimath></semx></fmt-stem>")
    expect(count(html, "AA")).to eq(1)
  end

  it "keeps the semantic stem when the formatted one is empty" do
    html = render("#{stem('a', 'AA')}<fmt-stem type=\"MathML\"/>")
    expect(count(html, "AA")).to eq(1)
  end

  it "keeps a stem with an empty MathML replacement inside a table cell" do
    table = Metanorma::Document::Components::Tables::TableBlock.from_xml(
      "<table><tbody><tr><td>#{stem('a', 'AA')}" \
      '<fmt-stem type="MathML"><semx element="stem" source="a">' \
      '<math xmlns="http://www.w3.org/1998/Math/MathML"/></semx></fmt-stem>' \
      "</td></tr></tbody></table>",
    )
    expect(count(renderer.render_table(table), "AA")).to eq(1)
  end

  it "applies the same rule inside a table cell" do
    table = Metanorma::Document::Components::Tables::TableBlock.from_xml(
      "<table><tbody><tr><td>#{stem('a', 'AA')}#{stem('b', 'BB')}" \
      "#{fmt_stem('a', 'AA')}</td></tr></tbody></table>",
    )
    html = renderer.render_table(table)
    expect([count(html, "AA"), count(html, "BB")]).to eq([1, 1])
  end
end
