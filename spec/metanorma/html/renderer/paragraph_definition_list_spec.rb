# frozen_string_literal: true

require "spec_helper"

# Presentation XML can place a definition list inside a paragraph (JIS
# writes inline key lists this way). The paragraph model did not map
# <dl>, so the list was lost.
RSpec.describe "HTML renderer definition list inside a paragraph" do
  let(:renderer) { Metanorma::Html::StandardRenderer.new }

  it "keeps the definition list" do
    para = Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(
      "<p xmlns='https://www.metanorma.org/ns/standoc' id='p1'>Preferred: " \
      "“widget”<dl id='dl1'><dt>Avoid:</dt><dd id='dd1'>“widgets”</dd></dl></p>",
    )

    html = renderer.render_paragraph(para)

    expect(html).to match(%r{<dt>Avoid:</dt>\s*<dd[^>]*>“widgets”})
  end
end
