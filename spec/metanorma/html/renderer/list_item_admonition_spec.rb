# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A warning placed inside a list step was not read by the list item model,
# so the whole admonition vanished from the page.
RSpec.describe "HTML renderer admonition in a list item" do
  def admonition
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    list = '<ol id="steps"><li id="step-1"><p id="step-1-p">Open the valve.</p>' \
           '<admonition id="step-warning" type="warning">' \
           '<p id="step-warning-p">Keep hands clear of the valve.</p>' \
           "</admonition></li></ol>"
    xml = File.read(fixture).sub(%r{(<clause id="[^"]*"[^>]*>)}, "\\1#{list}")
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    Nokogiri::HTML(html).at_css("#step-warning")
  end

  it "keeps the admonition inside the list item" do
    expect(admonition.ancestors("li").first["id"]).to eq("step-1")
    expect(admonition.text).to include("Keep hands clear of the valve.")
  end
end
