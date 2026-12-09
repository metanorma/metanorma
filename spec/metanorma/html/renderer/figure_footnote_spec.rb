# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A <fn> directly inside a figure (ISO figure footnote) used to be dropped
# from the visible page, losing its text against the legacy output.
RSpec.describe "HTML renderer figure footnote" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(File.read(path)),
      ),
    )
  end

  it "shows the footnote text under the figure" do
    text = page.css(".TableFootnote").map(&:text).join(" ").gsub(/\s+/, " ")
    expect(text).to include("was estimated to be 18,2 min for this example.")
  end

  it "has no return link, since a figure footnote has no inline marker" do
    figure = page.at_css("#figureC-1")
    note = figure.css(".TableFootnote").find { |n| n.text.include?("18,2 min") }
    expect(note.css("a.footnote-backref")).to be_empty
  end

  it "keeps return links on table footnotes that point at a real marker" do
    links = page.css("table .TableFootnote a.footnote-backref")
    expect(links).not_to be_empty
    links.each do |link|
      expect(page.at_css("[id='#{link['href'].delete_prefix('#')}']")).not_to be_nil
    end
  end
end
