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

  it "renders a hard line break in an entry as br markup" do
    entry = core::BibliographyEntry.new(
      anchor_name: "a",
      children: [
        core::TextContent.new(text: "Available at: "),
        core::LinkElement.new(target: "https://first.example/x"),
        core::HardLineBreakElement.new,
        core::TextContent.new(text: "https://second.example/y"),
      ],
    )
    expect(described_class.entry_markup(entry)).to include(
      %(<link target="https://first.example/x"/><br/>),
    )
  end

  it "keeps an explicit link's visible text in formattedref markup" do
    url = "https://example.com/x"
    link = core::LinkElement.new(target: url, content: url)
    link.set_attr("link-autolink", "false")
    entry = core::BibliographyEntry.new(
      anchor_name: "explicit",
      children: [core::TextContent.new(text: "See "), link],
    )
    expect(described_class.entry_markup(entry))
      .to include(%(<link target="#{url}">#{url}</link>))
  end

  it "leaves a bare URL autolink self-closing in formattedref markup" do
    url = "https://example.com/y"
    link = core::LinkElement.new(target: url, content: url)
    link.set_attr("link-autolink", "true")
    entry = core::BibliographyEntry.new(
      anchor_name: "autolink",
      children: [core::TextContent.new(text: "See "), link],
    )
    expect(described_class.entry_markup(entry))
      .to include(%(<link target="#{url}"/>))
  end

  it "keeps a bookmark in a formatted reference's markup" do
    ref = Metanorma::Document::FormattedReference.new(
      format: "application/x-isodoc+xml",
      content: %(<bookmark id="_1" anchor="MINEXII"/>),
    )
    expect(ref.content).to include(%(<bookmark id="_1" anchor="MINEXII"/>))
  end

  it "renders an inline anchor in an entry as a bookmark" do
    entry = core::BibliographyEntry.new(
      anchor_name: "anchored",
      children: [
        core::TextContent.new(text: "Text."),
        core::InlineElement.new(format_type: "anchor", target: "MINEXII"),
      ],
    )
    expect(described_class.entry_markup(entry)).to match(
      %r{<bookmark id="_[0-9a-f-]+" anchor="MINEXII"/>},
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
    expect(markup).to match(
      %r{<p id="_[0-9a-f-]+">Available at <link target="https://www\.iso\.org/obp"/></p></fn>},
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

  it "leaves a no-isobib citation's docidentifier untyped" do
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC,
      = Example
      :no-isobib:

      [bibliography]
      == Normative references

      * [[[ISO_128-30,ISO 128-30]]], ISO 128-30, _Technical drawings_
    ADOC
      format: :asciidoc,
    )
    attributes = Metanorma::Document::Builder::Attributes.from_document(
      document,
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for(
      :standoc, attributes,
    )
    entry = Array(document.children).grep(core::Bibliography).first
      .entries.first
    item = described_class.new(converter, attributes).resolve(entry)

    identifiers = Array(item.docidentifier)
    expect(identifiers.map(&:type)).to eq([nil])
    expect(identifiers.first.content.to_s).to eq("ISO 128-30")
  end

  it "strips the outer emphasis from an italicised reference title" do
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC,
      = Example
      :no-isobib:

      [bibliography]
      == Normative references

      * [[[ISO-IEC_guide-2,ISO/IEC GUIDE 2:2004]]], _Standardization and related activities -- General vocabulary_
    ADOC
      format: :asciidoc,
    )
    attributes = Metanorma::Document::Builder::Attributes.from_document(
      document,
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for(
      :standoc, attributes,
    )
    entry = Array(document.children).grep(core::Bibliography).first
      .entries.first
    item = described_class.new(converter, attributes).resolve(entry)

    title = item.title.first.content.to_s
    expect(title).not_to include("<em>")
    expect(title).to start_with("Standardization and related activities")
  end

  it "strips the outer emphasis from a reference title carrying a footnote" do
    document = Metanorma::Document::Builder::Source.parse(<<~ADOC,
      = Example
      :no-isobib:

      [bibliography]
      == Normative references

      * [[[iso_1764,ISO/TC 1764]]], _Quality management systems_{blank}footnote:[Available at https://www.iso.org/directives.]
    ADOC
      format: :asciidoc,
    )
    attributes = Metanorma::Document::Builder::Attributes.from_document(
      document,
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for(
      :standoc, attributes,
    )
    entry = Array(document.children).grep(core::Bibliography).first
      .entries.first
    item = described_class.new(converter, attributes).resolve(entry)

    title = item.title.first.content.to_s
    expect(title).to start_with("Quality management systems")
    expect(title).to include("<fn ")
  end

  it "numbers reference footnote markup by content after the body footnotes" do
    seen = { "See 13.3." => "1" }
    markup = ->(body) { %(<fn id="_x" reference="1"><p id="_y">#{body}</p></fn>) }
    obp = 'Available at <link target="https://www.iso.org/obp"/>.'
    other = 'Available at <link target="https://www.iso.org/directives"/> (in the section).'
    refs = [
      described_class.renumber_markup_footnotes(markup.call(obp), seen),
      described_class.renumber_markup_footnotes(markup.call(obp), seen),
      described_class.renumber_markup_footnotes(markup.call(other), seen),
    ].map { |fn| fn[/reference="([^"]*)"/, 1] }

    expect(refs).to eq(%w[2 2 3])
  end

  describe "#prefetch" do
    let(:recording_db_class) do
      Class.new(::Relaton::Db) do
        attr_reader :async_refs, :fetch_refs

        def initialize(*args)
          super
          @async_refs = []
          @fetch_refs = []
        end

        def fetch_async(ref, year = nil, opts = {}, &block)
          @async_refs << ref
          super
        end

        def fetch(ref, year = nil, opts = {})
          @fetch_refs << ref
          super
        end
      end
    end

    let(:bibliography_class) do
      Class.new(described_class) do
        attr_accessor :test_db

        private

        def db
          @test_db
        end
      end
    end

    let(:node) do
      Metanorma::Document::Builder::Attributes.new(
        "language" => "en",
        "docfile" => "test.adoc",
        "local-cache-only" => "spec/relatondb",
      )
    end

    let(:converter) do
      Metanorma::Document::Builder::FlavorConverter.for(:standoc, node)
    end

    let(:db) { recording_db_class.new(nil, "spec/relatondb/cache") }

    let(:bibliography) do
      instance = bibliography_class.new(converter, node)
      instance.test_db = db
      instance
    end

    let(:entries) do
      doi = "10.1515/9783110889406.257"
      [
        core::BibliographyEntry.new(
          anchor_name: "ref_a", document_id: doi,
          ref_text: "Heller, Gender and public space in a bilingual school",
        ),
        core::BibliographyEntry.new(
          anchor_name: "ref_b", document_id: doi,
          ref_text: "Heller, Gender and public space in a bilingual school",
        ),
        core::BibliographyEntry.new(
          anchor_name: "ref_c", document_id: "nofetch(Unfetched)",
          ref_text: "Unfetched reference",
        ),
      ]
    end

    it "prefetches records asynchronously and gives each entry its own item" do
      previous_offline = ::Relaton::Db.configuration.offline
      ::Relaton::Db.configuration.offline = true
      begin
        expect(bibliography.prefetch(entries)).to be(bibliography)
        doi = "10.1515/9783110889406.257"
        expect(db.async_refs).to eq([doi, doi])
        expect(db.fetch_refs).to eq([doi, doi])

        first = bibliography.resolve(entries[0])
        second = bibliography.resolve(entries[1])
        expect(first).not_to be(second)
        expect(first.anchor).to eq("ref_a")
        expect(second.anchor).to eq("ref_b")
        title = "Gender and public space in a bilingual school"
        expect(first.title.first.content).to include(title)
        expect(second.title.first.content).to include(title)
        expect(db.fetch_refs).to eq([doi, doi])
      ensure
        ::Relaton::Db.configuration.offline = previous_offline
      end
    end
  end
end
