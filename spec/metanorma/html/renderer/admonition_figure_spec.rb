# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A figure set inside an admonition (a boxed example with its picture) was
# not read by the admonition model, so the figure vanished from the page.
RSpec.describe "HTML renderer figure in an admonition" do
  def page
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    box = '<admonition id="boxed" type="important"><p id="boxed-p">Read this.</p>' \
          '<figure id="boxed-figure"><pre id="boxed-pre">figure body text</pre></figure>' \
          "</admonition>"
    xml = File.read(fixture).sub(%r{(<clause id="[^"]*"[^>]*>)}, "\\1#{box}")
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps the figure inside the admonition" do
    figure = page.at_css("#boxed-figure")
    expect(figure).not_to be_nil
    expect(figure.ancestors.map { |a| a["id"] }).to include("boxed")
    expect(figure.text).to include("figure body text")
  end
end
