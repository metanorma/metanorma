# frozen_string_literal: true

require "spec_helper"

module CitationLocalitySpecModels
  class DocIdentifier < Lutaml::Model::Serializable
    attribute :id, :string
  end

  class BibItem < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :docidentifier, DocIdentifier, collection: true
    attribute :title, :string, collection: true
  end

  class Section < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :title, :string
    attribute :autonum, :string
  end

  class Root < Lutaml::Model::Serializable
    attribute :bibdata, BibItem
    attribute :references, BibItem, collection: true
    attribute :sections, Section, collection: true
  end
end

RSpec.describe Metanorma::Document::SiteModel::ContentIndex do
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:collection) { Metanorma::Document::Collection }

  def doc_identifier(text)
    CitationLocalitySpecModels::DocIdentifier.new(id: text)
  end

  def bib_item(id:, docidentifiers: [], titles: [])
    CitationLocalitySpecModels::BibItem.new(
      id: id,
      anchor: id,
      docidentifier: docidentifiers.map { |text| doc_identifier(text) },
      title: titles,
    )
  end

  def root(bibdata:, references: [], sections: [])
    CitationLocalitySpecModels::Root.new(
      bibdata: bibdata,
      references: references,
      sections: sections,
    )
  end

  def section(id:, title:, number:)
    CitationLocalitySpecModels::Section.new(
      id: id,
      anchor: id,
      title: title,
      autonum: number,
    )
  end

  def entry(id, route)
    site_model::ViewEntry.new(
      id: id,
      route: route,
      node_type: "document",
      title: id,
      canonical_identity: "urn:test:#{id}",
      payload: collection::PayloadReference.new(
        family: "metanorma-document", ref: id,
      ),
    )
  end

  def resolution(document, doc_key)
    site_model::PayloadCatalog::Resolution.new(
      model: document,
      document: document,
      content: nil,
      source_ref: doc_key,
      doc_key: doc_key,
      family: "metanorma-document",
    )
  end

  def build_index(aliases: {})
    resolutions = {
      "spine" => resolution(spine_document, "spine"),
      "member" => resolution(member_document, "member"),
    }
    entries = [entry("spine", "/spine.html"), entry("member", "/member.html")]
    described_class.new(entries, resolutions, aliases: aliases)
  end

  def spine_document
    root(
      bibdata: bib_item(
        id: "spine-bibdata",
        docidentifiers: ["PDF-REF"],
        titles: ["PDF Reference"],
      ),
      references: [
        bib_item(
          id: "pdfa_appnote2_af",
          titles: ["PDF 2.0 Application Note 002: Associated Files"],
        ),
      ],
      sections: [
        section(
          id: "sec_associated",
          title: "Associated files",
          number: "14.13",
        ),
        section(
          id: "sec_namespace",
          title: "Namespace dictionary",
          number: "14.7.4.2",
        ),
        section(
          id: "sec_table_146",
          title: "Some table",
          number: "146",
        ),
        section(
          id: "sec_marked_content",
          title: "Marked content",
          number: "14.6",
        ),
      ],
    )
  end

  def member_document
    root(
      bibdata: bib_item(
        id: "member-bibdata",
        docidentifiers: ["AN-002 v2018-10-27 ed. 1"],
        titles: ["PDF 2.0 Application Note 002", "Associated Files"],
      ),
      references: [
        bib_item(
          id: "ISO_32000_2",
          docidentifiers: ["ISO 32000-2:2020"],
          titles: ["Document management — Portable document format"],
        ),
      ],
    )
  end

  it "resolves a bibliography entry by document identifier" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.targets["ISO_32000_2"]).to eq("/spine.html")
  end

  it "resolves a bibliography entry by title" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.targets["pdfa_appnote2_af"]).to eq("/member.html")
  end

  it "keeps a citation to the same document local" do
    index = build_index

    expect(index.targets["ISO_32000_2"]).to eq("/member.html#ISO_32000_2")
  end

  it "resolves a clause locality to the matching heading anchor" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.citation_locality_href("ISO_32000_2", "14.13"))
      .to eq("/spine.html#sec_associated")
  end

  it "resolves a titled locality to the matching heading anchor" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })
    locality = "14.7.4.2, Namespace dictionary"

    expect(index.citation_locality_href("ISO_32000_2", locality))
      .to eq("/spine.html#sec_namespace")
  end

  it "prefers the dotted heading number over a bare number" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.citation_locality_href("ISO_32000_2", "14.6"))
      .to eq("/spine.html#sec_marked_content")
  end

  it "resolves a clause locality prefixed with its type" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.citation_locality_href("ISO_32000_2", "clause:14.6"))
      .to eq("/spine.html#sec_marked_content")
  end

  it "does not resolve a table locality by heading number" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.citation_locality_href("ISO_32000_2", "table:146"))
      .to be_nil
  end

  context "with Relaton bibliography item data" do
    def standoc_root(part:, docid:, bibliography:)
      Metanorma::Standoc::Document::Root.from_xml(<<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
          <bibdata type="standard">
            <title language="en" type="title-intro">Automation systems and integration</title>
            <title language="en" type="title-main">Product data representation and exchange</title>
            <title language="en" type="title-part">Integrated generic resource: Part #{part}</title>
            <docidentifier type="test">#{docid}</docidentifier>
          </bibdata>
          <sections>
            <clause id="s1" obligation="normative" autonum="4.2">
              <title>Schema 1</title>
              <p id="p1">See <xref target="ref_b">B</xref> and <xref target="ext_ref">External</xref>.</p>
            </clause>
          </sections>
          <bibliography>
            <references id="_refs" normative="false">
              <title>Bibliography</title>
              #{bibliography}
            </references>
          </bibliography>
        </metanorma>
      XML
    end

    def relaton_bibitem(id, docid, part)
      <<~XML
        <bibitem id="#{id}" anchor="#{id}" type="standard">
          <formattedref>#{id}</formattedref>
          <docidentifier type="test">#{docid}</docidentifier>
          <title language="en" type="title-intro">Automation systems and integration</title>
          <title language="en" type="title-main">Product data representation and exchange</title>
          <title language="en" type="title-part">Integrated generic resource: Part #{part}</title>
        </bibitem>
      XML
    end

    let(:part_a) do
      standoc_root(
        part: "A", docid: "DEMO-A",
        bibliography: [
          relaton_bibitem("ref_b", "DEMO-B", "B"),
          relaton_bibitem("ext_ref", "EXT-1", "99"),
        ].join
      )
    end

    let(:part_b) do
      standoc_root(
        part: "B", docid: "DEMO-B",
        bibliography: [relaton_bibitem("ref_a", "DEMO-A", "A")].join
      )
    end

    let(:index) { described_class.new(relaton_entries, relaton_resolutions) }

    let(:fragment_index) do
      described_class.new(
        relaton_entries + [relaton_entry("part-a#s1", "/part-a/s1.html")],
        relaton_resolutions.merge("part-a#s1" => relaton_fragment),
      )
    end

    def relaton_entry(id, route)
      site_model::ViewEntry.new(
        id: id,
        route: route,
        node_type: "document",
        title: id,
        canonical_identity: "urn:test:#{id}",
        payload: collection::PayloadReference.new(
          family: "metanorma-document", ref: id,
        ),
      )
    end

    def relaton_resolution(document, key)
      site_model::PayloadCatalog::Resolution.new(
        model: document,
        document: document,
        content: nil,
        source_ref: key,
        doc_key: key,
        family: "metanorma-document",
      )
    end

    def relaton_resolutions
      {
        "part-a" => relaton_resolution(part_a, "part-a"),
        "part-b" => relaton_resolution(part_b, "part-b"),
      }
    end

    def relaton_entries
      [
        relaton_entry("part-a", "/part-a.html"),
        relaton_entry("part-b", "/part-b.html"),
      ]
    end

    def relaton_fragment
      site_model::PayloadCatalog::Resolution.new(
        model: part_a.sections.clause.first, document: part_a,
        content: nil, source_ref: "part-a#s1", doc_key: "part-a",
        family: "metanorma-document",
      )
    end

    it "indexes a bibliography entry's anchor from Relaton item data" do
      expect(index.targets).to include(
        "ext_ref" => "/part-a.html#ext_ref", "ref_a" => "/part-a.html",
      )
    end

    it "resolves a cross-document citation to the cited document's route" do
      expect(index.targets["ref_b"]).to eq("/part-b.html")
    end

    it "does not match a citation by a shared title component" do
      expect(index.targets["ext_ref"]).to eq("/part-a.html#ext_ref")
    end

    it "resolves a citation locality against the cited document's headings" do
      expect(index.citation_locality_href("ref_b", "4.2"))
        .to eq("/part-b.html#s1")
    end

    it "routes a clause fragment page's citation to the page carrying " \
       "the bibliography entry" do
      expect(fragment_index.targets).to include(
        "s1" => "/part-a/s1.html#s1",
        "ext_ref" => "/part-a.html#ext_ref",
        "ref_b" => "/part-b.html",
      )
    end

    context "with a local anchor shared by two documents" do
      let(:colliding_a) do
        standoc_root(
          part: "A", docid: "DEMO-A",
          bibliography: [
            relaton_bibitem("shared", "DEMO-B", "B"),
            relaton_bibitem("ext", "EXT-1", "99"),
          ].join
        )
      end

      let(:colliding_b) do
        standoc_root(
          part: "B", docid: "DEMO-B",
          bibliography: [
            relaton_bibitem("shared", "DEMO-A", "A"),
            relaton_bibitem("ext", "EXT-1", "99"),
          ].join
        )
      end

      let(:collision_index) do
        described_class.new(
          [relaton_entry("part-a", "/part-a.html"),
           relaton_entry("part-b", "/part-b.html")],
          {
            "part-a" => relaton_resolution(colliding_a, "part-a"),
            "part-b" => relaton_resolution(colliding_b, "part-b"),
          },
        )
      end

      it "resolves each document's citation and anchor in its own scope" do
        expect(collision_index.document_targets(colliding_a)).to include(
          "shared" => "/part-b.html",
          "ext" => "/part-a.html#ext",
        )
        expect(collision_index.document_targets(colliding_b)).to include(
          "shared" => "/part-a.html",
          "ext" => "/part-b.html#ext",
        )
      end

      it "resolves a citation locality in the citing document's scope" do
        expect(collision_index.citation_locality_href(
                 "shared", "4.2", document: colliding_a,
               )).to eq("/part-b.html#s1")
        expect(collision_index.citation_locality_href(
                 "shared", "4.2", document: colliding_b,
               )).to eq("/part-a.html#s1")
      end
    end
  end
end
