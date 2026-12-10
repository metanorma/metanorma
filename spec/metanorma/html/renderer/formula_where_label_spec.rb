# frozen_string_literal: true

require "spec_helper"

# Presentation XML writes the formula's "where" label as a keep-with-next
# paragraph in the document language. The template printed a fixed
# English "where," instead, so a localized label was lost.
RSpec.describe "HTML renderer formula where label" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  def formula_html(label_para)
    formula = Metanorma::Document::Components::AncillaryBlocks::FormulaBlock.from_xml(
      "<formula xmlns='https://www.metanorma.org/ns/standoc' id='f1'>" \
      "<stem type='AsciiMath'>w/g</stem>#{label_para}" \
      "<key><dl id='dl1'><dt>w</dt><dd><p id='p2'>widget count</p></dd></dl></key>" \
      "</formula>",
    )
    renderer.render(formula)
  end

  it "uses the label paragraph the presentation XML supplies" do
    expect(formula_html("<p keep-with-next='true'>wobei</p>"))
      .to include('<p class="formula-where">wobei</p>')
  end

  it "falls back to the English label without a label paragraph" do
    expect(formula_html("")).to include('<p class="formula-where">where,</p>')
  end
end
