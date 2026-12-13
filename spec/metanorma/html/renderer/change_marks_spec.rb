# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# Amended documents mark added and removed words with <add> and <del>.
# Both were read as empty elements, so the marked words (including the
# amendment tags around changed text) vanished from the page.
RSpec.describe "HTML renderer change marks" do
  %w[add del].each do |tag|
    it "omits #{tag} contributor metadata from plain text" do
      xml = "<p>Before <#{tag}>" \
            '<contrib-metadata date-time="2026-12-09T14:30:00+05:00">' \
            "<contributor><person><name>" \
            "<completename>Synthetic Editor</completename>" \
            "</name></person></contributor></contrib-metadata>" \
            "changed <em>words</em></#{tag}> after</p>"
      model = Metanorma::Document::Components::Paragraphs::ParagraphWithFootnote
        .from_xml(xml)

      expect(Metanorma::Html::StandardRenderer.new.extract_plain_text(model))
        .to eq("Before changed words after")
    end
  end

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

  it "keeps a change mark inside a presented title" do
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    scope_title = %(source="_ef5612fb-1e47-1246-b392-69a921308fcb">Scope)
    xml = File.read(fixture)
      .sub(scope_title, "#{scope_title}<add>A1 end</add>")
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    heading = Nokogiri::HTML(html).css("h1, h2").find do |h|
      h.text.include?("Scope")
    end
    expect(heading.at_css("ins.addition").text).to eq("A1 end")
  end

  it "keeps a change mark inside a formatted reference" do
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    ref = "<formattedref><em><span class=\"stddocTitle\">Cereals"
    xml = File.read(fixture).sub(ref, "<formattedref><add>A1 start</add>" \
                                      "<em><span class=\"stddocTitle\">Cereals")
    html = Metanorma::Html::Generator.generate(
      Metanorma::Iso::Document::Root.from_xml(xml),
    )
    expect(Nokogiri::HTML(html).css("ins.addition").map(&:text))
      .to include("A1 start")
  end
end
