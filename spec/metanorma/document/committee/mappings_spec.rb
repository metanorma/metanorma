# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Mappings do
  def organization(name, abbreviation = nil)
    Metanorma::Document::Relaton::Organization.new(
      name: [Metanorma::Document::Relaton::LocalizedName.from_xml("<name>#{name}</name>")],
      abbreviation: abbreviation,
    )
  end

  describe ".register" do
    it "keeps every registered mapping, once" do
      expect(described_class.register(described_class::Iso))
        .to eq(described_class::Iso)
      expect(described_class.registered).to eq([described_class::Iso,
                                                described_class::Iho])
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
      expect(described_class.resolve(nil)).to be_nil
    end

    it "answers nil for an organization no mapping reads" do
      expect(described_class.resolve(
               organization("Open Geospatial Consortium", "OGC"),
             )).to be_nil
    end
  end
end
