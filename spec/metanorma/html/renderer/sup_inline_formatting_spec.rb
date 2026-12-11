# frozen_string_literal: true

require "spec_helper"

# Bold or emphasis inside a superscript, as in a footnote marker written
# "widget<sup><strong>1</strong></sup>". The superscript model did not
# map them, so the marker printed as an empty <sup>.
RSpec.describe "HTML renderer superscript with inline formatting" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "keeps bold and emphasis inside the superscript" do
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
      "<p xmlns='https://www.metanorma.org/ns/standoc' id='p1'>widget" \
      "<sup><strong>1</strong></sup> and gadget<sup><em>n</em></sup></p>",
    )

    expect(renderer.render_paragraph(para))
      .to include("widget<sup><strong>1</strong></sup> and gadget<sup><em>n</em></sup>")
  end
end
