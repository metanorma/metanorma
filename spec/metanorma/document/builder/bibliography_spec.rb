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

  it "wraps a title footnote in fn markup" do
    entry = core::BibliographyEntry.new(
      anchor_name: "ISO_7001",
      children: [
        core::TextContent.new(text: "ISO 7001"),
        core::FootnoteElement.new(children: [
          core::TextContent.new(text: "Available at "),
          core::LinkElement.new(target: "https://www.iso.org/obp"),
        ]),
      ],
    )
    markup = described_class.entry_markup(entry)
    expect(markup).to include("<fn id=\"_" )
    expect(markup).to include(
      %(<p>Available at <link target="https://www.iso.org/obp"/></p></fn>),
    )
  end

  it "substitutes AsciiDoc built-in attributes in entry text" do
    entry = core::BibliographyEntry.new(
      anchor_name: "ISO_7001",
      children: [core::TextContent.new(text: "ISO 7001{blank}Available at")],
    )
    expect(described_class.entry_markup(entry)).to eq("ISO 7001Available at")
  end

  it "strips characters XML 1.0 forbids from a fetched Relaton record" do
    xml = <<~XML
      <bibdata type="standard">
        <title language="en" script="Latn" type="main">Reference</title>
        <relation type="instanceOf">
          <bibitem type="standard">
            <title language="en" script="Latn" type="main">Nested</title>
            <abstract language="en" script="Latn">within ITU\x1eT\u00a0H.248.</abstract>
          </bibitem>
        </relation>
      </bibdata>
    XML
    item = ::Relaton::Bib::Item.from_xml(xml)
    clean = described_class.sanitize_record(item)

    abstract = clean.relation.first.bibitem.abstract.first.content
    expect(abstract).to eq("within ITUT\u00a0H.248.")
    expect(clean.to_xml).not_to match(described_class::XML_FORBIDDEN_CONTROLS)
  end

  it "returns a record without forbidden characters unchanged" do
    xml = '<bibdata type="standard"><title language="en" ' \
          'script="Latn" type="main">Reference</title></bibdata>'
    item = ::Relaton::Bib::Item.from_xml(xml)

    expect(described_class.sanitize_record(item)).to be(item)
    expect(described_class.sanitize_record(nil)).to be_nil
  end

  it "drops a footnote that opens the entry title" do
    entry = core::BibliographyEntry.new(
      anchor_name: "IEC_604172",
      children: [
        core::TextContent.new(text: "{blank}"),
        core::FootnoteElement.new(children: [
          core::TextContent.new(text: "Available at "),
        ]),
        core::TextContent.new(text: ", IEC 604172"),
      ],
    )
    markup = described_class.entry_markup(entry)
    expect(markup).not_to include("<fn")
    expect(markup).to eq(", IEC 604172")
  end
end
