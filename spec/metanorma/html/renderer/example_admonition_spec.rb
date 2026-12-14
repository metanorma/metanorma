# frozen_string_literal: true

require "spec_helper"

# An example can hold an admonition. The example model did not map
# <admonition>, so its text never reached the page.
RSpec.describe "HTML renderer admonition inside an example" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "renders the admonition once inside the example" do
    example = Metanorma::Document::Components::AncillaryBlocks::ExampleBlock.from_xml(
      "<example xmlns='https://www.metanorma.org/ns/standoc' id='e1'>" \
      "<p id='p1'>Widget sample.</p>" \
      "<admonition id='a1' type='caution'>" \
      "<p id='p2'>Invented caution on the widget sample.</p></admonition>" \
      "</example>",
    )

    html = renderer.render(example)

    expect(html.scan("Invented caution on the widget sample.").size).to eq(1)
  end
end
