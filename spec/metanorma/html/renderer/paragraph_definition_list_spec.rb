# frozen_string_literal: true

require "spec_helper"

# Presentation XML can place a definition list or a key inside a
# paragraph (JIS writes inline key lists this way). The paragraph model
# mapped neither, so they were lost.
RSpec.describe "HTML renderer definition list or key inside a paragraph" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "keeps the definition list" do
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
      "<p xmlns='https://www.metanorma.org/ns/standoc' id='p1'>Preferred: " \
      "“widget”<dl id='dl1'><dt>Avoid:</dt><dd id='dd1'>“widgets”</dd></dl></p>",
    )

    html = renderer.render_paragraph(para)

    expect(html).to match(%r{<dt>Avoid:</dt>\s*<dd[^>]*>“widgets”})
  end

  it "keeps a key placed inside a paragraph" do
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
      "<p xmlns='https://www.metanorma.org/ns/standoc' id='p1'>Widget code." \
      "<key><dl id='dl2'><dt>a)</dt><dd id='dd2'><p id='p2'>Invented key entry.</p>" \
      "</dd></dl></key></p>",
    )

    expect(renderer.render_paragraph(para)).to include("Invented key entry.")
  end
end
