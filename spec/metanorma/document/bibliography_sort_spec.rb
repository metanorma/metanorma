# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Document::BibliographySort do
  def publisher(name, abbreviation)
    Relaton::Bib::Organization.new(
      name: [Relaton::Bib::TypedLocalizedString.new(content: name)],
      abbreviation: Relaton::Bib::LocalizedString.new(content: abbreviation),
    )
  end

  def item(code, docnumber: nil, title: "Title", publisher_abbr: "ISO",
           docid_type: "ISO")
    organization = publisher("Organization #{publisher_abbr}", publisher_abbr)
    contributor = Relaton::Bib::Contributor.new(
      role: [Relaton::Bib::Contributor::Role.new(type: "publisher")],
      organization: organization,
    )
    Relaton::Bib::ItemData.new(
      docidentifier: [Relaton::Bib::Docidentifier.new(
        type: docid_type, content: code, primary: true,
      )],
      docnumber: docnumber,
      title: [Relaton::Bib::Title.new(type: "main", content: title)],
      contributor: [contributor],
    )
  end

  def formatted_item(content)
    Relaton::Bib::ItemData.new(
      formattedref: Metanorma::Document::FormattedReference.new(
        format: "application/x-isodoc+xml", content: content,
      ),
      docidentifier: [Relaton::Bib::Docidentifier.new(
        type: "metanorma", content: "[1]",
      )],
    )
  end

  it "sorts formatted references by their text content, not their markup" do
    items = [
      formatted_item("<smallcap>Standard</smallcap> reference"),
      formatted_item("Nitrogen reference"),
    ]
    sorted = described_class.new(flavor: "iso").sort(items)
    expect(sorted.map { |item| item.formattedref.content }).to eq(
      ["Nitrogen reference", "<smallcap>Standard</smallcap> reference"],
    )
  end

  it "orders ISO references by document number" do
    items = [
      item("ISO 31000:2018", docnumber: "31000", title: "Risk"),
      item("ISO 14064-1:2018", docnumber: "14064", title: "GHG"),
      item("ISO 14001:2015", docnumber: "14001", title: "EMS"),
    ]
    sorted = described_class.new(flavor: "iso").sort(items)
    expect(sorted.map { |i| i.docidentifier.first.content }).to eq(
      ["ISO 14001:2015", "ISO 14064-1:2018", "ISO 31000:2018"],
    )
  end

  it "ranks ISO, then IEC, then other standards, then non-standards" do
    items = [
      item("https://doi.org/10.1/x", docid_type: "DOI",
                                     title: "Paper", publisher_abbr: "Wiley"),
      item("ASTM D1234", docnumber: "1234", title: "ASTM",
                                            publisher_abbr: "ASTM"),
      item("IEC 60000", docnumber: "60000", title: "IEC",
                                            publisher_abbr: "IEC"),
      item("ISO 1000", docnumber: "1000", title: "ISO",
                                          publisher_abbr: "ISO"),
    ]
    sorted = described_class.new(flavor: "iso").sort(items)
    expect(sorted.map { |i| i.title.first.content }).to eq(
      %w[ISO IEC ASTM Paper],
    )
  end

  it "accepts per-document publisher rank overrides" do
    node = Metanorma::Document::Builder::Attributes.new(
      "sort-biblio-oiml" => "1: OIML",
    )
    items = [
      item("ISO 1000", docnumber: "1000", title: "ISO",
                                          publisher_abbr: "ISO"),
      item("OIML R 1", docnumber: "1", title: "OIML",
                                       publisher_abbr: "OIML"),
    ]
    sorted = described_class.new(flavor: "iso", node: node).sort(items)
    expect(sorted.first.title.first.content).to eq("OIML")
  end

  it "leaves the order alone when the document disables sorting" do
    node = Metanorma::Document::Builder::Attributes.new(
      "sort-biblio" => "false",
    )
    items = [
      item("ISO 31000:2018", docnumber: "31000", title: "Risk"),
      item("ISO 14001:2015", docnumber: "14001", title: "EMS"),
    ]
    sorted = described_class.new(flavor: "iso", node: node).sort(items)
    expect(sorted.map { |i| i.title.first.content }).to eq(%w[Risk EMS])
  end
end
