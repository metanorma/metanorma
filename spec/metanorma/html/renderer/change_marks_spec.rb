# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Amended documents mark added and removed words with <add> and <del>.
# Both were read as empty elements, so the marked words (including the
# amendment tags around changed text) vanished from the page.
RSpec.describe "HTML renderer change marks" do
  def paragraph
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    marked = '<p id="marked">Keep <add>new <em>words</em></add> ' \
             "and <del>old words</del> here.</p>"
    xml = File.read(fixture).sub(%r{(<clause id="[^"]*"[^>]*>)}, "\\1#{marked}")
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    Nokogiri::HTML(html).at_css("p#marked")
  end

  it "keeps added words, with their inline markup, as an insertion" do
    ins = paragraph.at_css("ins.addition")
    expect(ins.text).to eq("new words")
    expect(ins.at_css("em").text).to eq("words")
  end

  it "keeps removed words as a deletion" do
    expect(paragraph.at_css("del.deletion").text).to eq("old words")
  end

  it "keeps the text order around the marks" do
    expect(paragraph.text.gsub(/\s+/, " "))
      .to eq("Keep new words and old words here.")
  end
end
