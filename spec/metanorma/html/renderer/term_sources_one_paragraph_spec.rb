# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# OGC, ITU and the other standoc-model flavors carry a term's sources as
# <source> elements (the model has no fmt-termsource). isodoc prints them as
# one "[SOURCE: A; B]" line; the renderer printed one line per source.
RSpec.describe "HTML renderer term with several sources" do
  let(:path) do
    File.expand_path("../../../fixtures/ogc/19-004/document.presentation.xml",
                     __dir__)
  end
  let(:sources) do
    [["iso19103", "ISO 19103:2015, definition 4.14"],
     ["iso19156", "ISO 19156:2011(E), definition 4.3"]].map do |id, text|
      '<source status="identical" type="authoritative">' \
        "<origin bibitemid=\"#{id}\" type=\"inline\" " \
        "citeas=\"#{text[0, 14]}\">#{text}</origin></source>"
    end.join
  end
  let(:xml) do
    File.read(path).sub(%r{(<term id="indoor_space".*?)(</term>)}m) do
      "#{Regexp.last_match(1)}#{sources}#{Regexp.last_match(2)}"
    end
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Ogc::Document::Root.from_xml(xml),
      ),
    )
  end

  it "prints all sources of a term in one SOURCE line" do
    lines = page.css("#indoor_space p.term-source").map(&:text)
    expect(lines).to eq(
      ["[SOURCE: ISO 19103:2015, definition 4.14; " \
       "ISO 19156:2011(E), definition 4.3]"],
    )
  end
end
