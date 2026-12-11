# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A pseudocode figure holds paragraphs and source code instead of an
# image. The renderer only drew images and preformatted text, so such a
# figure rendered empty.
RSpec.describe "HTML renderer figure with paragraphs" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub(
      %r{(<figure id="figureA-1".*?)(</figure>)}m,
      "\\1<p id=\"pseudo-1\"><strong>initially</strong> <em>Widget</em></p>" \
      "<sourcecode id=\"pseudo-2\"><body>do gadget enddo</body></sourcecode>\\2",
    )
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps the paragraphs and source code inside the figure" do
    figure = page.at_css("#figureA-1")
    expect(figure.at_css("p#pseudo-1")&.text).to eq("initially Widget")
    expect(figure.text).to include("do gadget enddo")
  end
end
