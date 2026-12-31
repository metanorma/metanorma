# frozen_string_literal: true

require "spec_helper"
require "pubid"

RSpec.describe IsoDoc::PresentationXMLConvert do
  subject(:converter) { described_class.new({}) }

  describe "#pubid_parse" do
    def pubid_memo
      Metanorma::Context.current.fetch(:isodoc_pubid_parse_memo) { {} }
    end

    it "returns the same annotation for repeated parses of one identifier" do
      first = converter.pubid_parse("ISO 7301:2011")
      second = converter.pubid_parse("ISO 7301:2011")

      expect(first).not_to be_nil
      expect(second).to eq(first)
      expect(pubid_memo).to include("ISO 7301:2011")
    end

    it "memoizes the nil verdict of identifiers no flavor parses" do
      gibberish = "QQZ WWXX 99Y"

      expect(converter.pubid_parse(gibberish)).to be_nil
      expect(converter.pubid_parse(gibberish)).to be_nil
    end

    it "keeps distinct identifiers independent" do
      iso = converter.pubid_parse("ISO 7301:2011")
      ieee = converter.pubid_parse("IEEE Std 802.11")

      expect(ieee).not_to eq(iso)
    end
  end
end
