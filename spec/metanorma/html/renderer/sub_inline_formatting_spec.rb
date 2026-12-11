# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A subscript may carry emphasis ("HRC<sub><em>i</em></sub>"): the
# emphasised text must stay inside the subscript.
RSpec.describe "HTML renderer subscript formatting" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }

  def paragraph_html(inner)
    renderer.render_paragraph(
      Metanorma::Document::Components::Paragraphs::ParagraphBlock
        .from_xml(%(<p id="p1">#{inner}</p>)),
    )
  end

  it "keeps emphasis inside a subscript" do
    expect(paragraph_html("HRC<sub><em>i</em></sub>")).to include("HRC<sub><em>i</em></sub>")
  end

  it "keeps the order of text and emphasis inside a subscript" do
    expect(paragraph_html("y<sub>a<strong>b</strong>c</sub>"))
      .to include("y<sub>a<strong>b</strong>c</sub>")
  end
end
