# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A figure can hold a preformatted block (ASCII art, computer output)
# instead of an image. The renderer only drew images, so such a figure
# printed its caption and lost its content.
RSpec.describe "HTML renderer figure with a preformatted block" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub(
      %r{(<figure id="figureA-1".*?)(</figure>)}m,
      "\\1<pre id=\"ascii-art\">+--+\n| &#x3c;x&#x3e; |\n+--+</pre>\\2",
    )
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps the preformatted text inside the figure" do
    pre = page.at_css("#figureA-1 pre")
    expect(pre).not_to be_nil
    expect(pre.text).to eq("+--+\n| <x> |\n+--+")
  end
end
