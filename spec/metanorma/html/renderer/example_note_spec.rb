# frozen_string_literal: true

require "spec_helper"

# An example can hold a note. The example model maps <note>, but the
# example's child walk had no entry for notes, so the note was dropped.
RSpec.describe "HTML renderer note inside an example" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "renders the note once inside the example" do
    example = Metanorma::Document::Components::AncillaryBlocks::ExampleBlock.from_xml(
      "<example xmlns='https://www.metanorma.org/ns/standoc' id='e1'>" \
      "<p id='p1'>Widget sample.</p>" \
      "<note id='n1'><p id='p2'>Invented note on the widget sample.</p></note>" \
      "</example>",
    )

    html = renderer.render(example)

    expect(html.scan("Invented note on the widget sample.").size).to eq(1)
  end
end
