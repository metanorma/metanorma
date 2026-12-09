# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Tracked-change text (ITU puts a deleted term name in <strike>) and other
# inline formatting inside a <semx> used to be dropped at parse time, so a
# term name wrapped in <strike> printed as an empty <strong></strong>.
RSpec.describe "HTML renderer inline formatting inside semx" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub(
      %r{(<semx element="expression/name" source="[^"]+">)paddy(</semx>)},
      '\1<strike>struck</strike> <underline>marked</underline> ' \
      '<smallcap>caps</smallcap>\2',
    )
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps struck, underlined and small-caps text inside the term name" do
    expect(xml).to include("<strike>struck</strike>")
    strong = page.css("strong").find { |node| node.text.include?("struck") }
    expect(strong).not_to be_nil
    expect(strong.at_css("s").text).to eq("struck")
    expect(strong.at_css("u").text).to eq("marked")
    expect(strong.at_css("span.small-caps").text).to eq("caps")
  end
end
