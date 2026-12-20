# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Transformer do
  let(:transformer) { described_class.new(register: committee_register) }

  describe "an ITU-T study group" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("itu/sg17.presentation.xml"),
      )
    end

    it "resolves the study group in its sector's scheme at the document date" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.type).to eq("Group")
      expect(Metanorma::Document::PlainText.call(subdivision.name))
        .to eq("Study Group 17")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "itu-t-sg",
        notation: "SG17",
        at: "2024-06-01",
        ref: "https://relaton.org/units/itu-t/sg17",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an ITU-R study group" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("itu/sg1.presentation.xml"),
      )
    end

    it "spells the notation as the ITU-R sector does and reads the sector from the Bureau" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.unit_ref).to have_attributes(
        scheme: "itu-r-sg",
        notation: "SG 1",
        at: "2024-06-01",
        ref: "https://relaton.org/units/itu-r/sg1",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an ITU-T advisory group" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("itu/tsag.presentation.xml"),
      )
    end

    it "names the advisory group by its bare TSAG notation" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.unit_ref).to have_attributes(
        scheme: nil,
        notation: "TSAG",
        at: "2024-06-01",
        ref: "https://relaton.org/units/itu-t/tsag",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an ITU study group the register does not hold" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("itu/sg99.presentation.xml"),
      )
    end

    it "reports the reference as stated and carries no unit reference" do
      result = transformer.call(document)
      subdivision = result.contributors.first.organization.subdivision.first

      expect(subdivision.unit_ref).to be_nil
      expect(result.unresolved.length).to eq(1)
      expect(result.unresolved.first).to have_attributes(
        scheme: "itu-t-sg", notation: "SG99",
        name: "Study Group 99", type: "Group"
      )
      expect(result.unresolved.first.reason).to include("names no unit")
    end
  end

  describe "an IETF working group stated by its acronym" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("ietf/quic.presentation.xml"),
      )
    end

    it "resolves the working group in the acronym scheme" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(subdivision.type).to eq("Workgroup")
      expect(Metanorma::Document::PlainText.call(subdivision.name)).to eq("QUIC")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "acronym",
        notation: "quic",
        at: "2021-05-01",
        ref: "https://relaton.org/units/ietf/quic",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an IETF working group stated by its name" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("ietf/quic-name.presentation.xml"),
      )
    end

    it "derives the acronym from the name and keeps the name as stated" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "author")
        .organization.subdivision.first

      expect(Metanorma::Document::PlainText.call(subdivision.name))
        .to eq("QUIC Working Group")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "acronym",
        notation: "quic",
        ref: "https://relaton.org/units/ietf/quic",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "an IEEE committee" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("ieee/lmsc.presentation.xml"),
      )
    end

    it "resolves the committee name to its ieee-acronym unit" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "authorizer")
        .organization.subdivision.first

      expect(subdivision.type).to eq("Committee")
      expect(Metanorma::Document::PlainText.call(subdivision.name))
        .to eq("LAN/MAN Standards Committee")
      expect(subdivision.unit_ref).to have_attributes(
        scheme: "ieee-acronym",
        notation: "LMSC",
        at: "2022-07-29",
        ref: "https://relaton.org/units/ieee/lmsc",
      )
    end

    it "reports the committee no unit names" do
      result = transformer.call(document)

      expect(result.unresolved.length).to eq(1)
      expect(result.unresolved.first).to have_attributes(
        notation: "Standards Staff Engineering Committee",
        name: "Standards Staff Engineering Committee",
        type: "Committee",
      )
    end
  end

  describe "an IEEE working group" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("ieee/8023.presentation.xml"),
      )
    end

    it "resolves the first subdivision the register names" do
      result = transformer.call(document)
      subdivision = committee_contributor(result, type: "authorizer")
        .organization.subdivision.first

      expect(subdivision.unit_ref).to have_attributes(
        scheme: "ieee-project",
        notation: "802.3",
        at: "2022-07-29",
        ref: "https://relaton.org/units/ieee/802.3",
      )
      expect(result.unresolved).to be_empty
    end
  end

  describe "a GB committee" do
    let(:document) do
      Metanorma::Document::Root.from_xml(
        presentation_fixture("gb/food-products.presentation.xml"),
      )
    end

    it "emits the one shape with the committee name as the subdivision" do
      result = transformer.call(document)
      contributor = result.contributors.find do |candidate|
        Array(candidate.role).any? { |role| role.type == "technical-committee" }
      end

      expect(Metanorma::Document::PlainText.call(contributor.organization.name))
        .to eq("GB")
      expect(contributor.organization.abbreviation).to eq("GB")
      subdivision = contributor.organization.subdivision.first
      expect(subdivision.type).to eq("Technical committee")
      expect(Metanorma::Document::PlainText.call(subdivision.name))
        .to eq("Food products")
      expect(subdivision.unit_ref).to be_nil
    end

    it "reports the committee the register cannot hold" do
      result = transformer.call(document)

      expect(result.unresolved.length).to eq(1)
      expect(result.unresolved.first).to have_attributes(
        notation: "Food products", name: "Food products",
        type: "technical-committee"
      )
      expect(result.unresolved.first.reason)
        .to eq("Food products names no unit in the register")
    end

    it "leaves the document's author contributor unchanged" do
      result = transformer.call(document)

      expect(result.contributors.first).to equal(document.bibdata.contributor.first)
    end
  end
end
