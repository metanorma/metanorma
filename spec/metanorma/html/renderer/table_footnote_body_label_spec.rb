# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Under a table, the footnote shows the label its presentation XML body
# (<fmt-fn-body>) carries, which can differ from the in-text marker: JIS
# prints "注a)" for marker "a)". JIS also places the bodies in a tfoot
# cell rather than on the table.
RSpec.describe "HTML renderer table footnote body label" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:fn_id) { "_7f565b99-e0c9-500f-f734-d7552daaca57" }

  def presentation(in_tfoot:)
    doc = Nokogiri::XML(File.read(path))
    table = doc.at_xpath("//*[local-name()='table'][@id='table1']")
    container = table.at_xpath("./*[local-name()='fmt-footnote-container']")
    body = container.at_xpath("./*[local-name()='fmt-fn-body'][@target='#{fn_id}']")
    body.at_xpath(".//*[local-name()='span'][@class='fmt-caption-label']")
      .children.first.add_previous_sibling("Invented-")
    if in_tfoot
      td = table.at_xpath("./*[local-name()='tfoot']//*[local-name()='td']")
      td.add_child(container.remove)
    end
    doc.to_xml
  end

  def footnote_row(xml)
    page = Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
    page.at_css("#table1 td.table-footnotes").text
  end

  it "labels the footnote as its body does" do
    expect(footnote_row(presentation(in_tfoot: false))).to include("Invented-a")
  end

  it "finds the bodies in a tfoot cell" do
    expect(footnote_row(presentation(in_tfoot: true))).to include("Invented-a")
  end

  # A footnote first cited in a table note or a tfoot cell belongs to the
  # table too, not to the document's endnote list.
  { "a table note" => "./*[local-name()='note']//*[local-name()='p']",
    "a tfoot cell" => "./*[local-name()='tfoot']//*[local-name()='td']" }
    .each do |place, xpath|
    it "keeps a footnote cited in #{place} under the table" do
      doc = Nokogiri::XML(File.read(path))
      table = doc.at_xpath("//*[local-name()='table'][@id='table1']")
      fn = table.at_xpath(".//*[local-name()='fn']")
      moved = fn.dup
      moved["id"] = "_moved_fn"
      moved["target"] = "_moved_target"
      moved["reference"] = "z"
      moved.xpath(".//*[local-name()='fmt-fn-label']").each(&:remove)
      moved.at_xpath(".//*[local-name()='p']").content = "Moved footnote body"
      table.at_xpath(xpath).add_child(moved)

      page = Nokogiri::HTML(
        Metanorma::Html::Generator.generate(
          Metanorma::Iso::Document::Root.from_xml(doc.to_xml),
        ),
      )

      expect(page.at_css("#table1 td.table-footnotes").text)
        .to include("Moved footnote body")
      expect(page.text.scan("Moved footnote body").size).to eq(1)
    end
  end
end
