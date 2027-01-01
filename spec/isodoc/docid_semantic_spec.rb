# frozen_string_literal: true

require "spec_helper"
require "pubid"

RSpec.describe Metanorma::Presentation::XMLConvert do
  subject(:converter) { described_class.new({}) }

  def pubid_memo
    Metanorma::Context.current.fetch(:isodoc_pubid_parse_memo) { {} }
  end

  before { Metanorma::Context.current.reset!(:isodoc_pubid_parse_memo) }
  after { Metanorma::Context.current.reset!(:isodoc_pubid_parse_memo) }

  describe "#pubid_parse" do
    it "returns the same annotation for repeated parses of one identifier" do
      first = converter.pubid_parse("ISO 7301:2011")
      second = converter.pubid_parse("ISO 7301:2011")

      expect(first).not_to be_nil
      expect(second).to eq(first)
      expect(pubid_memo["ISO 7301:2011"]).to eq(first)
    end

    it "memoizes the nil verdict of identifiers no flavor parses" do
      gibberish = "QQZ WWXX 99Y"

      expect(converter.pubid_parse(gibberish)).to be_nil
      expect(converter.pubid_parse(gibberish)).to be_nil
      expect(pubid_memo).to have_key(gibberish)
      expect(pubid_memo[gibberish]).to be_nil
    end

    it "keeps distinct identifiers independent" do
      iso = converter.pubid_parse("ISO 7301:2011")
      ieee = converter.pubid_parse("IEEE Std 802.11")

      expect(ieee).not_to eq(iso)
    end
  end

  describe "#pubid_parse_many" do
    # Each outcome the per-identifier walk can reach: annotated by the
    # first or a later flavor, unchanged (a flavor parsed without a
    # round trip), and nil (no flavor parsed).
    let(:identifiers) do
      ["ISO 7301:2011", "ISO 10303-41:2025(E)", "RFC 1738", "ab/cd",
       "express/action_schema.action", "urn:iso:std:iso:10303:-41:en",
       "HTML", "QQZ WWXX 99Y", "iso 9001"]
    end

    it "memoizes what the per-identifier walk returns for every outcome" do
      expected = identifiers.to_h do |string|
        Metanorma::Context.current.reset!(:isodoc_pubid_parse_memo)
        [string, converter.pubid_parse(string)]
      end

      Metanorma::Context.current.reset!(:isodoc_pubid_parse_memo)
      converter.pubid_parse_many(identifiers)

      identifiers.each do |string|
        expect(pubid_memo).to have_key(string)
        expect(pubid_memo[string]).to eq(expected[string])
      end
    end

    it "keeps existing memoized verdicts and fills only the missing ones" do
      memo = pubid_memo
      memo["ISO 7301:2011"] = "cached verdict"
      converter.pubid_parse_many(["ISO 7301:2011", "RFC 1738"])

      expect(memo["ISO 7301:2011"]).to eq("cached verdict")
      expect(memo["RFC 1738"]).to eq(converter.pubid_parse("RFC 1738"))
      expect(memo["RFC 1738"]).to include("1738")
    end

    it "de-duplicates identifiers in one batch" do
      converter.pubid_parse_many(["ISO 7301:2011", "ISO 7301:2011"])

      expect(pubid_memo.keys).to eq(["ISO 7301:2011"])
    end
  end

  describe "#std_docid_semantic_prefetch" do
    let(:annotating) do
      Class.new(described_class) do
        def annotate_docid?(_id)
          true
        end
      end.new({})
    end

    it "warms the normalized identifiers the annotation looks up" do
      annotating.std_docid_semantic_prefetch(
        ["ISO 7301:2011", "[ISO 7301:2011]", "ISO\u00a07301:2011",
         "IEV", "[12]", "12", nil, ""],
      )

      expect(pubid_memo.keys).to eq(["ISO 7301:2011"])
      expect(annotating.std_docid_semantic("ISO 7301:2011"))
        .to include('<span class="publisher">ISO</span>')
    end

    it "does nothing for a converter that does not annotate identifiers" do
      converter.std_docid_semantic_prefetch(["ISO 7301:2011"])

      expect(pubid_memo).to be_empty
    end
  end
end
