# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A <sourcecode> body can carry inline elements (isodoc marks highlighted
# text as <span class="highlight">). They are not part of the listing, but
# the renderer escaped them and printed the tags as code text.
RSpec.describe "HTML renderer sourcecode with inline markup in the body" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub('<body>puts "Hello, world."',
                        '<body>puts <span class="highlight">"Hello"</span>, ' \
                        "&#x3c;world&#x3e;")
  end
  let(:code) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    ).at_css("figure.sourcecode pre").text
  end

  it "shows only the listing text, not the markup tags" do
    expect(xml).to include('<span class="highlight">')
    expect(code).to include('puts "Hello", <world>')
    expect(code).not_to include("span")
  end
end
