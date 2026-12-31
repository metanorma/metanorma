# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/document/relaton"

RSpec.describe "Relaton::Core::DateParser compatibility" do
  describe "unparseable free-text dates" do
    it "casts a date whose leading word matches the month pattern to nil" do
      expect(Relaton::Bib::StringDate.cast("circa 2000")).to be_nil
    end

    it "casts an out-of-range ISO-shaped date to nil" do
      expect(Relaton::Bib::StringDate.cast("2000-13-45")).to be_nil
    end

    it "does not raise when parsing through the module" do
      parser = Class.new { include Relaton::Core::DateParser }.new
      expect(parser.parse_date("circa 2000")).to be_nil
      expect(parser.parse_date("circa 2000", str: false)).to be_nil
    end
  end

  describe "normal dates" do
    it "keeps the year-only form" do
      expect(Relaton::Bib::StringDate.cast("2012").to_s).to eq("2012")
    end

    it "keeps the ISO date form" do
      expect(Relaton::Bib::StringDate.cast("2012-02-03").to_s).to eq("2012-02-03")
    end

    it "normalises a month-name date to its ISO month" do
      expect(Relaton::Bib::StringDate.cast("February 2012").to_s).to eq("2012-02")
    end

    it "returns a Date object when not asking for a string" do
      parser = Class.new { include Relaton::Core::DateParser }.new
      expect(parser.parse_date("2012-02-03", str: false))
        .to eq(Date.new(2012, 2, 3))
    end
  end
end
