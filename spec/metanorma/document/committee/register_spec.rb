# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Committee::Register do
  let(:register) { committee_register }
  let(:ieee_schemes) { %w[ieee-acronym ieee-project] }

  describe "#resolve" do
    it "resolves a scheme-qualified reference to the unit record" do
      resolution = register.resolve(scheme: "itu-t-sg", notation: "SG17")

      expect(resolution).to be_resolved
      expect(resolution.unit.id).to eq("https://relaton.org/units/itu-t/sg17")
      expect(resolution.scheme).to eq("itu-t-sg")
      expect(resolution.notation).to eq("SG17")
    end

    it "reports a notation the register does not hold" do
      resolution = register.resolve(scheme: "itu-t-sg", notation: "SG99")

      expect(resolution).not_to be_resolved
      expect(resolution.unit).to be_nil
      expect(resolution.reason).to include("names no unit")
    end
  end

  describe "#resolve_name" do
    it "resolves a name the register records, answering its identifier" do
      resolution = register.resolve_name("Ethernet Working Group",
                                         schemes: ieee_schemes)

      expect(resolution).to be_resolved
      expect(resolution.unit.id).to eq("https://relaton.org/units/ieee/802.3")
      expect(resolution.scheme).to eq("ieee-project")
      expect(resolution.notation).to eq("802.3")
    end

    it "matches a name contained in the name the register records" do
      resolution = register.resolve_name("LAN/MAN Standards Committee",
                                         schemes: ieee_schemes)

      expect(resolution).to be_resolved
      expect(resolution.unit.id).to eq("https://relaton.org/units/ieee/lmsc")
      expect(resolution.scheme).to eq("ieee-acronym")
      expect(resolution.notation).to eq("LMSC")
    end

    it "narrows the name to the schemes the caller states" do
      resolution = register.resolve_name("quic", schemes: %w[ieee-acronym])

      expect(resolution).not_to be_resolved
      expect(resolution.reason).to eq("quic names no unit in the register")
    end

    it "reports a name no unit states" do
      resolution = register.resolve_name("Standards Staff Engineering Committee")

      expect(resolution).not_to be_resolved
      expect(resolution.reason)
        .to eq("Standards Staff Engineering Committee names no unit in the register")
    end
  end
end
