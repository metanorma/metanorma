# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Register do
  let(:register) { committee_register }

  describe "#resolve" do
    it "resolves an ISO reference to the unit record" do
      resolution = register.resolve(scheme: "iso-reference", notation: "ISO/TC 1")

      expect(resolution).to be_resolved
      expect(resolution.unit.id).to eq("https://relaton.org/units/iso/45432")
      expect(resolution.unit.names.first.text).to eq("Screw threads")
      expect(resolution.unit.kind.shared).to eq("technical-committee")
    end

    it "resolves an IHO abbreviation to the unit record" do
      resolution = register.resolve(scheme: "iho-abbreviation", notation: "HSSC")

      expect(resolution).to be_resolved
      expect(resolution.unit.id).to eq("https://relaton.org/units/iho/hssc")
      expect(resolution.unit.names.first.text)
        .to eq("Hydrographic Services and Standards Committee")
      expect(resolution.unit.kind.shared).to eq("standards-committee")
    end

    it "answers the record current at the reference's date" do
      resolution = register.resolve(scheme: "itu-r-wp", notation: "WP 6B",
                                    at: "2024-01-01")

      expect(resolution.unit.id).to eq("https://relaton.org/units/itu-r/wp-6b-2023")
    end

    it "reports a designation the register holds for several units" do
      resolution = register.resolve(scheme: "itu-r-wp", notation: "WP 6B")

      expect(resolution).not_to be_resolved
      expect(resolution.unit).to be_nil
      expect(resolution.reason).to include("names several units")
    end

    it "reports a notation the register does not hold" do
      resolution = register.resolve(scheme: "iho-abbreviation", notation: "TSMAD")

      expect(resolution).not_to be_resolved
      expect(resolution.unit).to be_nil
      expect(resolution.reason)
        .to eq("iho-abbreviation TSMAD names no unit in the register")
    end
  end
end
