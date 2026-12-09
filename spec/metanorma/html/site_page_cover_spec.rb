# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/site/builder"

# The document page of a site shows the cover and the boilerplate. The ISO
# renderer writes them through render_coverpage and render_boilerplate_section;
# other flavors through the front-matter component.
RSpec.describe "site document page cover and boilerplate" do
  let(:boilerplate) do
    '<boilerplate><legal-statement><clause id="lb"><title>Copyright notice</title>' \
      "<p>Invented boilerplate words.</p></clause></legal-statement></boilerplate>"
  end

  def xml(flavor, extra = "")
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="#{flavor}">
        <bibdata type="standard"><title language="en" type="title-main">Lantern kite cover title</title><docidentifier type="ISO">ISO 99999</docidentifier><ext><doctype>international-standard</doctype></ext></bibdata>
        #{extra}
        <sections><clause id="c"><title>T</title><fmt-title>1 T</fmt-title><p>Body.</p></clause></sections>
      </metanorma>
    XML
  end

  def document_page(model, flavor)
    collection = Metanorma::DocumentCollection::Root.new(
      doc_container: [Metanorma::DocumentCollection::DocContainer.new(id: "d")],
    )
    Dir.mktmpdir do |out|
      Metanorma::Document::Site::Builder.new(
        collection, documents: { "d" => model }, flavor: flavor
      ).build(out)
      return File.read(File.join(out, "d/index.html"))
    end
  end

  # The title also appears in the page heading and the navigation, so the
  # cover is identified by its own markup.
  def cover_title_markup(page)
    page[%r{<div class="cover-title">.{0,600}?Lantern kite cover title}m]
  end

  it "shows the ISO cover and boilerplate" do
    page = document_page(Metanorma::Iso::Document::Root.from_xml(xml("iso", boilerplate)), "iso")
    expect(cover_title_markup(page)).not_to be_nil
    expect(page).to include("Invented boilerplate words.")
  end

  it "shows the ISO cover when there is no boilerplate" do
    page = document_page(Metanorma::Iso::Document::Root.from_xml(xml("iso")), "iso")
    expect(cover_title_markup(page)).not_to be_nil
    expect(page).not_to include("Invented boilerplate words.")
  end

  it "keeps the front matter fallback for a flavor without those methods" do
    page = document_page(Metanorma::Standoc::Document::Root.from_xml(xml("standoc")), nil)
    expect(cover_title_markup(page)).not_to be_nil
  end
end
