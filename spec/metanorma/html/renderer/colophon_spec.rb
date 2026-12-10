# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/html"

# The ISO renderer, and the flavors that build on it (JIS, Plateau, ITU,
# IEEE), assemble the document without walking the root's colophon.
RSpec.describe "Document colophon" do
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
end
