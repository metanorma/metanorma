# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# JIS and other flavors wrap the reference identifier in <strong> inside
# <biblio-tag>. The model used to drop that element, leaving only ", " in
# the rendered reference.
RSpec.describe "HTML renderer biblio-tag with strong identifier" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:page) do
    xml = File.read(path).sub(%r{<biblio-tag>.*?</biblio-tag>},
                              "<biblio-tag><strong>ISO 9999</strong>, </biblio-tag>")
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps the identifier in the reference entry" do
    pubids = page.css(".ref-pubid").map { |n| n.text.strip }
    expect(pubids).to include(a_string_matching(/ISO 9999/))
  end
end
