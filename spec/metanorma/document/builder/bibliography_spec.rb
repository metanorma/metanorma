# frozen_string_literal: true

require_relative "../../../spec_helper"
require "ceradoc"

RSpec.describe Metanorma::Document::Builder::Bibliography do
  core = Ceradoc::CoreModel

  it "renders an entry's italic reference text as em markup" do
    text = "Diesel and domestic heating fuels -- Determination"
    entry = core::BibliographyEntry.new(
      anchor_name: "ip_309", document_id: "nofetch(IP 309)",
      ref_text: text,
      children: [core::ItalicElement.new(content: text)],
    )
    expect(described_class.entry_markup(entry)).to eq(
      "<em>Diesel and domestic heating fuels\u2009\u2014\u2009Determination</em>",
    )
  end

  it "applies the typographic substitutions to plain text children" do
    entry = core::BibliographyEntry.new(
      anchor_name: "inter",
      children: [core::TextContent.new(text: "Annex VI -- as amended")],
    )
    expect(described_class.entry_markup(entry)).to eq(
      "Annex VI\u2009\u2014\u2009as amended",
    )
  end

  it "leaves an entry without typed children to its flattened text" do
    entry = core::BibliographyEntry.new(
      anchor_name: "plain", ref_text: "Plain reference",
    )
    expect(described_class.entry_markup(entry)).to be_nil
  end
end
