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
end
