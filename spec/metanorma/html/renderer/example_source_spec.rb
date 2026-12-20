# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# An example can cite where it comes from (<fmt-source>, e.g. "(Source: ...)");
# the example model did not read it, so the citation was dropped from the page.
RSpec.describe "HTML renderer source attribution in an example" do
  def render_block(klass, xml)
    Metanorma::Html::StandardRenderer.new.render(klass.from_xml(xml))
  end

  it "renders the source line after the example body" do
    html = render_block(
      Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
      %(<example id="e1"><p id="e1p">Sample text.</p>\
        <fmt-source>(Source: Rules of Work)</fmt-source></example>),
    )
    expect(html).to include("Sample text.", "Source: Rules of Work")
    expect(html.index("Sample text.")).to be < html.index("Source: Rules of Work")
  end
end
