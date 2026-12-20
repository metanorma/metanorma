# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Transformer do
  let(:transformer) { described_class.new(register: committee_register) }

  describe "the ISO sample's committee contributors" do
    subject(:result) { transformer.call(document) }

    let(:document) do
      Metanorma::Iso::Document::Root.from_xml(
        File.read(File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                                   __dir__), encoding: "utf-8"),
      )
    end

    it "emits the one committee shape for the preparing committee" do
      author = committee_contributor(result, type: "author")
      subdivision = author.organization.subdivision.first

      expect(Array(author.role).map(&:type)).to eq(["author"])
      expect(Metanorma::Document::PlainText.call(author.organization.name))
        .to eq("International Organization for Standardization")
      expect(author.organization.abbreviation).to eq("ISO")
      expect(subdivision.type).to eq("Subcommittee")
      expect(Metanorma::Document::PlainText.call(subdivision.name))
        .to eq("Cereals and pulses")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "iso-reference",
        notation: "ISO/TC 34/SC 4",
        at: nil,
        ref: "https://relaton.org/units/iso/47874",
      )
    end

    it "serializes the unit reference on the subdivision" do
      xml = committee_contributor(result, type: "author").to_xml

      expect(xml).to include("<unitRef")
      expect(xml).to include('scheme="iso-reference"')
      expect(xml).to include('notation="ISO/TC 34/SC 4"')
      expect(xml).not_to include("<identifier")
    end

    it "reports the working group the register does not hold" do
      expect(result.unresolved.length).to eq(1)
      expect(result.unresolved.first).to have_attributes(
        scheme: "iso-reference",
        notation: "ISO/TC 34/SC 4/WG 4",
        name: "Amylose in rice",
        type: "Workgroup",
      )
    end

    it "passes the contributors that are not committee contributors through unchanged" do
      source = Array(document.bibdata.contributor)

      expect(result.contributors[0]).to equal(source[0]) # author organization
      expect(result.contributors[2]).to equal(source[2]) # authorizer agency
      expect(result.contributors[3]).to equal(source[3]) # secretariat
      expect(result.contributors[4]).to equal(source[4]) # publisher
    end

    it "leaves the document unchanged" do
      result
      source = Array(document.bibdata.contributor)[1]

      expect(source.organization.subdivision.first.type).to eq("Technical committee")
      expect(source.organization.subdivision.first.unit_ref).to be_nil
    end
  end

  describe "an ISO committee the register holds" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("iso/tc-1.presentation.xml"),
      )
    end

    it "resolves the reference ISO/TC 1 at the document date" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.type).to eq("Technical committee")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "iso-reference",
        notation: "ISO/TC 1",
        at: "2020-05-01",
        ref: "https://relaton.org/units/iso/45432",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an IHO document" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("iho/s102-bibdata.presentation.xml"),
      )
    end

    it "emits the one shape for the committee the document names" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.type).to eq("Committee")
      expect(Metanorma::Document::PlainText.call(subdivision.name)).to eq("hssc")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "iho-abbreviation",
        notation: "HSSC",
        at: "2022-10",
        ref: "https://relaton.org/units/iho/hssc",
      )
    end

    it "reports the retired workgroup code the register does not hold" do
      result = transformer.call(document)

      expect(result.unresolved.length).to eq(1)
      expect(result.unresolved.first).to have_attributes(
        scheme: "iho-abbreviation", notation: "TSMAD",
        name: "tsmad", type: "Workgroup"
      )
    end
  end

  describe "a document with no committee fields" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("iso/directives-part2-bibdata.presentation.xml"),
      )
    end

    it "passes every contributor through unchanged and reports nothing" do
      result = transformer.call(document)
      source = Array(document.bibdata.contributor)

      expect(result.contributors.length).to eq(source.length)
      result.contributors.each_with_index do |contributor, index|
        expect(contributor).to equal(source[index])
      end
      expect(result.unresolved).to be_empty
    end
  end
end
