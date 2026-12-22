# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A <fn> directly inside a figure (ISO figure footnote) used to be dropped
# from the visible page, losing its text against the legacy output.
RSpec.describe "HTML renderer figure footnote" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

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

  # The figure's key defines this footnote, so it shows there, once.
  it "shows the footnote text in the figure key" do
    definition = page.at_css("#figureC-1 dd").text.gsub(/\s+/, " ")
    expect(definition).to include("was estimated to be 18,2 min for this example.")
  end

  it "does not repeat the text outside the key" do
    expect(page.text.scan("was estimated to be 18,2 min").size).to eq(1)
  end

  it "keeps return links on table footnotes that point at a real marker" do
    links = page.css("table .TableFootnote a.footnote-backref")
    expect(links).not_to be_empty
    links.each do |link|
      expect(page.at_css("[id='#{link['href'].delete_prefix('#')}']")).not_to be_nil
    end
  end
end
