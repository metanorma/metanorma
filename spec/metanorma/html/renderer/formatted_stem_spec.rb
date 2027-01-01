# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A lone numeral in a stem is formatted by presentation XML
# (maths_just_numeral): the MathML is replaced by the formatted value as
# text inside the fmt-stem's semx (e.g. 0x17 for 23). The HTML renderer
# must render that formatted value, not fall back to the semantic stem's
# decimal MathML (metanorma/metanorma-pdfa#181, metanorma/metanorma#1870).
RSpec.describe "formatted number stems in the HTML renderer" do
  def input(paragraph)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="standoc">
        <bibdata type="standard"><title language="en">test</title><language>en</language><script>Latn</script></bibdata>
        <sections><clause id="c1"><title>Test</title><p id="p1">#{paragraph}</p></clause></sections>
      </metanorma>
    XML
  end

  def presentation_xml(paragraph)
    Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input(paragraph), true)
  end

  def parse(xml)
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
  end

  def html(xml)
    Metanorma::Html::Generator.generate(parse(xml))
  end

  def page(xml)
    moxml_html(html(xml))
  end

  def stem(content)
    math = %(<math xmlns="http://www.w3.org/1998/Math/MathML">#{content}</math>)
    %(<stem type="MathML">#{math}</stem>)
  end

  it "renders the formatted value of a lone numeral, not its decimal MathML" do
    paragraph = stem(%(<mn data-metanorma-numberformat="base='16',base_prefix='0x',hex_capital='true'">23</mn>))
    pres = presentation_xml(paragraph)
    expect(pres).to include(">0x17</semx>")

    rendered = html(pres)
    shown = moxml_html(rendered).at_css("span.stem")

    expect(shown.text).to eq("0x17")
    expect(shown.text).not_to include("23")
    expect(rendered).to include("0x17")
    expect(rendered).not_to include("<mn>23</mn>")
  end

  it "renders the superscript scientific notation adds to the formatted value" do
    paragraph = stem(%(<mn data-metanorma-numberformat="notation='scientific'">1234567</mn>))
    doc = page(presentation_xml(paragraph))

    expect(doc.at_css("span.stem").inner_html).to eq("1.234567 × 10<sup>6</sup>")
    expect(doc.at_css("span.stem").text).not_to include("1234567")
  end

  it "keeps a non-numeral formula as MathML" do
    paragraph = stem("<mi>x</mi><mo>+</mo><mn>1</mn>")
    doc = page(presentation_xml(paragraph))

    expect(doc.css("#p1 math").size).to eq(1)
    expect(doc.at_css(".math-container math")&.inner_html).to include("<mi>x</mi>", "<mo>+</mo>")
    expect(doc.at_css(".math-container")["data-stem-formats"]).to include("x + 1")
  end

  it "emits no pretty-print whitespace around the formatted value" do
    paragraph = stem(%(<mn data-metanorma-numberformat="base='16',base_prefix='0x',hex_capital='true'">23</mn>))
    rendered = html(presentation_xml(paragraph))
    shown = moxml_html(rendered).at_css("span.stem")

    expect(shown.text).to eq("0x17")
    expect(rendered).not_to match(/>\s+0x17\s+</)
  end

  it "keeps the semantic stem when the rendered stem carries no math" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <sections><clause id="c1"><p id="p1">
          <stem id="s1" type="MathML"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math></stem>
          <fmt-stem type="MathML"><semx element="stem" source="s1"><math xmlns="http://www.w3.org/1998/Math/MathML"></math></semx></fmt-stem>
        </p></clause></sections>
      </metanorma>
    XML
    doc = page(xml)

    expect(doc.css("#p1 math").size).to eq(1)
    expect(doc.at_css("#p1 math")&.inner_html).to include("<mi>x</mi>")
  end

  it "escapes text from the formatted stem" do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <sections><clause id="c1"><p id="p1">
          <fmt-stem type="MathML"><semx element="stem" source="s1">0x17 &lt; 2 &amp; 3</semx></fmt-stem>
        </p></clause></sections>
      </metanorma>
    XML
    rendered = html(xml)

    expect(rendered).to include("0x17 &lt; 2 &amp; 3")
    expect(moxml_html(rendered).at_css("span.stem").text).to eq("0x17 < 2 & 3")
  end
end
