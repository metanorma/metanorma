# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# Presentation XML hides a references section whose bibitems are all
# hidden and single hidden bibitems (collection cross-reference
# bookkeeping); isodoc prints neither. A section-split page is a
# fragment of a larger document's presentation XML and keeps isodoc's
# document-wide numbers.
RSpec.describe "References hidden from the rendered HTML" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  let(:fixture) do
    File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
  end

  def parse(xml, flavor)
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class(flavor).from_xml(xml)
  end

  def render_html(xml, flavor = "iso")
    Metanorma::Html::Generator.generate(parse(xml, flavor))
  end

  it "omits a hidden references section and hidden bibitems" do
    hidden_norm = '<references id="hidden-norm" normative="true" ' \
      'hidden="true" displayorder="0">' \
      '<title id="hidden-t">Hidden Normative References</title>' \
      '<fmt-title depth="1"><semx element="title" source="hidden-t">' \
      "Hidden Normative References</semx></fmt-title>" \
      "<p>HIDDENPROSE</p>" \
      '<bibitem id="hidden-b" type="standard" hidden="true">' \
      "<formattedref format=\"text/plain\">HIDDENREF</formattedref></bibitem>" \
      "</references>"
    visible_bib = '<references id="visible-bib" normative="false" ' \
      'displayorder="20">' \
      '<title id="vb-t">Visible Bibliography</title>' \
      '<fmt-title depth="1"><semx element="title" source="vb-t">' \
      "Visible Bibliography</semx></fmt-title>" \
      '<bibitem id="vis-b" type="standard">' \
      "<formattedref format=\"text/plain\">VISIBLEREF</formattedref></bibitem>" \
      '<bibitem id="hid-b" type="standard" hidden="true">' \
      "<formattedref format=\"text/plain\">HIDDENBIB</formattedref></bibitem>" \
      "</references>"
    xml = File.read(fixture)
      .sub("<bibliography>") { |open| open + hidden_norm + visible_bib }
    html = render_html(xml)
    expect(html).not_to include("Hidden Normative References")
    expect(html).not_to include("HIDDENPROSE")
    expect(html).not_to include("HIDDENREF")
    expect(html).not_to include("HIDDENBIB")
    expect(html).to include("VISIBLEREF")
  end

  it "renders a visible normative references section as a numbered top-level section" do
    html = render_html(File.read(fixture))
    expect(html).to match(
      %r{<div id="_abcb7ae7-60f0-df21-3427-7338eefaba45"><h1><span class="caption-label">2</span>},
    )
    expect(html).to include('class="norm-ref-entry"')
    expect(html).not_to include(
      '<div id="_abcb7ae7-60f0-df21-3427-7338eefaba45"><h1 class="section-sub">',
    )
  end

  # The collection cross-reference preprocessor restamps the root type
  # of a section-split page with its internal key; the page keeps the
  # whole document's isodoc autonums and must not be renumbered as a
  # standalone document.
  it "keeps isodoc's numbers on a section-split presentation fragment" do
    invented = File.expand_path(
      "../../../fixtures/label_parity/invented.presentation.xml", __dir__
    )
    xml = File.read(invented).sub('flavor="standoc"', 'flavor="iso"')
    complete = render_html(xml)
    expect(complete).to include("Table</span> 1</span>")
    expect(complete).not_to include("Table</span> 5</span>")

    fragment = render_html(xml.sub('type="presentation"', 'type="ABCDEFGH"'))
    expect(fragment).to include("Table</span> 5</span>",
                                "Figure</span> 4</span>")
    expect(fragment).not_to include("Table</span> 1</span>")
  end
end
