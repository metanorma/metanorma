# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# GB writes a term name as one <string language="..."> per language inside
# the name's <semx>. The strings were dropped at parse time, so the term
# printed an empty <strong></strong>.
RSpec.describe "HTML renderer language strings inside semx" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub(
      %r{(<semx element="expression/name" source="[^"]+">)paddy(</semx>)},
      '\1<string language="en">paddy</string><string language="zh"/>\2',
    )
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "keeps the text of each language string in the term name" do
    expect(xml).to include('<string language="en">paddy</string>')
    expect(page.css("strong").map(&:text)).to include("paddy")
  end
end
