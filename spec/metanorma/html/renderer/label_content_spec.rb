# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe "Presentation label content" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  def example_from_xml(label)
    Metanorma::Document::Components::AncillaryBlocks::ExampleBlock.from_xml(
      "<example id='example'><name>Semantic name</name>#{label}" \
      "<p>Body text.</p></example>",
    )
  end

  it "preserves spaces across nested caption markup and escapes the label once" do
    example = example_from_xml(
      "<fmt-name><span>EXEMPLE <semx>2</semx> — </span>" \
      "<span>A &amp; B</span></fmt-name>",
    )

    html = renderer.render_example(example)

    expect(html).to include("EXEMPLE 2 — A &amp; B")
    expect(html.scan("EXEMPLE").size).to eq(1)
    expect(html).not_to include("Semantic name", "&amp;amp;")
  end

  it "falls back to the semantic name without a presentation label" do
    html = renderer.render_example(example_from_xml(""))

    expect(html).to include("Semantic name")
    expect(html).to include("Body text.")
  end

  it "falls back to the semantic name for an empty presentation label" do
    html = renderer.render_example(example_from_xml("<fmt-name> </fmt-name>"))

    expect(html).to include("Semantic name")
  end

  it "retains interleaved text while normalizing caption whitespace" do
    example = example_from_xml(
      "<fmt-name>Before <span>middle <semx>2</semx> after</span>" \
      "&#160; end</fmt-name>",
    )

    expect(renderer.fmt_name_text(example)).to eq("Before middle 2 after end")
  end
end
