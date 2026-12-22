# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Mappings do
  def organization(name, abbreviation = nil)
    Metanorma::Document::Relaton::Organization.new(
      name: [Metanorma::Document::Relaton::LocalizedName.from_xml("<name>#{name}</name>")],
      abbreviation: abbreviation,
    )
  end

  def contributor(organization_xml, role: "author", description: "committee")
    description_xml = description ? "<description>#{description}</description>" : ""
    Metanorma::Document::Relaton::ContributionInfo.from_xml(
      "<contributor><role type=\"#{role}\">#{description_xml}</role>" \
      "#{organization_xml}</contributor>",
    )
  end

  describe ".register" do
    it "keeps every registered mapping, once" do
      expect(described_class.register(described_class::Iso))
        .to eq(described_class::Iso)
      expect(described_class.registered).to eq(
        [described_class::Iso, described_class::Iho, described_class::Itu,
         described_class::Ietf, described_class::Ieee, described_class::Gb],
      )
    end
  end

  describe ".resolve" do
    it "answers the mapping that reads the organization" do
      expect(described_class.resolve(
               organization("International Organization for Standardization", "ISO"),
             )).to eq(described_class::Iso)
      expect(described_class.resolve(
               organization("International Hydrographic Organization"),
             )).to eq(described_class::Iho)
      expect(described_class.resolve(
               organization("International Telecommunication Union", "ITU"),
             )).to eq(described_class::Itu)
      expect(described_class.resolve(
               organization("Internet Engineering Task Force", "IETF"),
             )).to eq(described_class::Ietf)
      expect(described_class.resolve(
               organization("Institute of Electrical and Electronic Engineers", "IEEE"),
             )).to eq(described_class::Ieee)
      expect(described_class.resolve(nil)).to be_nil
    end

    it "reads a committee contributor of the organization the mapping covers" do
      itu = contributor(
        "<organization><name>International Telecommunication Union</name>" \
        "<subdivision type=\"Group\"><name>Study Group 17</name></subdivision>" \
        "</organization>",
      )
      expect(described_class.resolve(itu)).to eq(described_class::Itu)
    end

    it "reads the GB committee contributor, whose organization name is the committee" do
      gb = contributor(
        "<organization><name>Food products</name></organization>",
        role: "technical-committee", description: nil,
      )
      expect(described_class.resolve(gb)).to eq(described_class::Gb)
    end

    it "answers nil for an organization no mapping reads" do
      expect(described_class.resolve(
               organization("Open Geospatial Consortium", "OGC"),
             )).to be_nil
    end
  end
end
