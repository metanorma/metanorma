# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# metanorma-pdfa#138 / #142: the new HTML renderer must keep the Rouge token
# markup from <fmt-sourcecode>, preserve its line breaks, and include the
# source-highlighter CSS retargeted to the new `.sourcecode pre` markup.
RSpec.describe "HTML renderer sourcecode Rouge highlighting" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:html) do
    Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(File.read(path)),
    )
  end
  let(:page) { Nokogiri::HTML(html) }
  let(:pre) { page.at_css("figure.sourcecode pre") }

  it "keeps Rouge token spans and their classes" do
    expect(pre.css("span.nb").map(&:text)).to include("puts")
    expect(pre.css("span.s2").text).to eq('"Hello, world."')
    expect(pre.css("span.k").map(&:text)).to include("do", "end")
  end

  it "preserves source line breaks" do
    expect(pre.text.lines.size).to eq(4)
    expect(pre.text).to include("puts \"Hello, world.\"\n")
  end

  it "includes source-highlighter CSS retargeted to .sourcecode pre" do
    expect(html).to include(".sourcecode pre .nb")
    expect(html).to include("#C34E00")
  end
end
