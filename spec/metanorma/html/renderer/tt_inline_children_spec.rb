# frozen_string_literal: true

require "spec_helper"

# Monospace text can hold emphasis and scripts (a URI template with an
# italic placeholder). The tt model mapped only text, so they were lost.
RSpec.describe "HTML renderer monospace with inline children" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "keeps emphasis, strong text and scripts inside tt" do
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
      "<p id='p1'><tt>http://example.org/<em>widget</em>/" \
      "<strong>v</strong>H<sub>2</sub>x<sup>3</sup></tt></p>",
    )

    html = renderer.render_paragraph(para)

    expect(html).to include("<tt>http://example.org/<em>widget</em>/" \
                            "<strong>v</strong>H<sub>2</sub>x<sup>3</sup></tt>")
  end
end
