# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# A bibliography can list a schema in a source code block between its entries.
RSpec.describe "Source code in a references section" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  def render(references)
    fixture = File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
    xml = File.read(fixture)
      .sub("<bibliography>") { |open| "#{open}#{references}" }
    # Nokogiri reads only the generated HTML, never the document XML.
    html = Nokogiri::HTML(Metanorma::Html::Generator.generate(
                            Metanorma::Iso::Document::Root.from_xml(xml),
                          ))
    html.css("script, style").remove
    html.text
  end

  it "prints the block between the sentences around it" do
    references = '<references normative="false"><p>BEFORE</p>' \
                 '<sourcecode id="sc"><body>REFSOURCE</body></sourcecode>' \
                 "<p>AFTER</p></references>"

    expect(render(references)).to match(/BEFORE.*REFSOURCE.*AFTER/m)
  end

  # A metanorma release can map the quote but not yet the source block.
  it "does not fail on a block the document model leaves out" do
    references = '<references normative="false"><p>PROSE</p><quote id="q"><p>Q</p>' \
                 '</quote><sourcecode id="sc"><body>REFSOURCE</body>' \
                 "</sourcecode></references>"

    expect(render(references)).to include("PROSE")
  end
end
