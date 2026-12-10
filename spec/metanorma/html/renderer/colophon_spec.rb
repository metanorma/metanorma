# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/html"

# The ISO renderer, and the flavors that build on it (JIS, Plateau, ITU,
# IEEE), assemble the document without walking the root's colophon.
RSpec.describe "Document colophon" do
  let(:root) { Metanorma::Standoc::Document::Root.from_xml(xml) }
  let(:renderer) { Metanorma::Html::StandardRenderer.new }
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en">Colophon sample</title><docidentifier>TST 1</docidentifier><language>en</language></bibdata>
        <sections><clause id="c"><title>Scope</title><p>Body text.</p></clause></sections>
        <colophon><clause id="col"><p>Colophon publisher line</p></clause></colophon>
      </metanorma>
    XML
  end

  it "renders the colophon once in the ISO-style document" do
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    html = Metanorma::Iso::Html::Renderer.new.generate_full_document(root)
    expect(html.scan("Colophon publisher line").size).to eq(1)
    expect(html.index("Body text.")).to be < html.index("Colophon publisher line")
  end

  it "renders the colophon once in the standard document" do
    root = Metanorma::Standoc::Document::Root.from_xml(xml)
    html = Metanorma::Html::StandardRenderer.new.generate_full_document(root)
    expect(html.scan("Colophon publisher line").size).to eq(1)
  end

  it "does not ship the draft pull request body" do
    expect(File).not_to exist(File.expand_path("../../../../.body", __dir__))
  end

  context "when the site renderer replaces the colophon with a link" do
    let(:site_node) { double(parent: nil) }
    let(:link) { '<p class="site-subpage"><a href="colophon.html">Colophon</a></p>' }

    before do
      allow(renderer).to receive(:site_page).and_return(double(node: site_node))
      allow(renderer).to receive(:render).and_call_original
      allow(renderer).to receive(:render).with(root.colophon).and_return(link)
    end

    it "does not add a colophon link to a section page's footnotes" do
      allow(site_node).to receive(:parent).and_return(Object.new)
      allow(renderer).to receive(:render).with(root) do
        renderer.render_footnotes_section
      end

      expect(renderer.generate_body(root)).not_to include(link)
    end

    it "emits only one colophon link on the standard document page" do
      expect(renderer.generate_body(root).scan(link).size).to eq(1)
    end
  end
end
