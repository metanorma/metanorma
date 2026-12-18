# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# A bibliography can list a schema in a source code block between its entries.
RSpec.describe "Source code in a references section" do
  it "prints the block between the sentences around it" do
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    references = '<references normative="false"><p>BEFORE</p>' \
                 '<sourcecode id="sc"><body>REFSOURCE</body></sourcecode>' \
                 "<p>AFTER</p></references>"
    xml = File.read(fixture)
      .sub("<bibliography>") { |open| "#{open}#{references}" }
    # Nokogiri reads only the generated HTML, never the document XML.
    html = Nokogiri::HTML(Metanorma::Html::Generator.generate(
                            Metanorma::Iso::Document::Root.from_xml(xml),
                          ))
    html.css("script, style").remove

    expect(html.text).to match(/BEFORE.*REFSOURCE.*AFTER/m)
  end
end
