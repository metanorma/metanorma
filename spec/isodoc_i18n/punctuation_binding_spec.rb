require_relative "../../lib/utils/html_entities"
require "spec_helper"

RSpec.describe IsoDoc::I18n do
  describe "punctuation binding" do
    let(:fullwidth_comma) { [0xFF0C].pack("U") }
    let(:ideographic_comma) { [0x3001].pack("U") }
    let(:ideographic_full_stop) { [0x3002].pack("U") }
    let(:left_double_quotation) { [0x201C].pack("U") }
    let(:right_double_quotation) { [0x201D].pack("U") }
    let(:left_corner_bracket) { [0x300C].pack("U") }
    let(:left_white_corner_bracket) { [0x300E].pack("U") }

    it "overlays the resolved profile marks over the pack bytes" do
      c = IsoDoc::I18n.new("ja", "Jpan",
                           punctuation: { profile: "jpn-Jpan", variant: "jis" })
      punct = c.get["punct"]
      expect(punct["comma"]).to eq fullwidth_comma
      expect(punct["period"]).to eq ideographic_full_stop
      expect(punct["open-quote"]).to eq left_double_quotation
      expect(punct["close-quote"]).to eq right_double_quotation
    end

    it "switches the tradition by the named variant" do
      c = IsoDoc::I18n.new("ja", "Jpan",
                           punctuation: { profile: "jpn-Jpan",
                                          variant: "koumbun" })
      punct = c.get["punct"]
      expect(punct["comma"]).to eq ideographic_comma
      expect(punct["open-quote"]).to eq left_corner_bracket
      expect(punct["open-nested-quote"]).to eq left_white_corner_bracket
    end

    it "keeps the profile's own default variant when none is named" do
      c = IsoDoc::I18n.new("zh", "Hant",
                           punctuation: { profile: "zho-Hant-HK" })
      expect(c.get["punct"]["open-quote"]).to eq left_corner_bracket
    end

    it "switches the HK tradition by the named variant" do
      c = IsoDoc::I18n.new("zh", "Hant",
                           punctuation: { profile: "zho-Hant-HK",
                                          variant: "english_influenced" })
      expect(c.get["punct"]["open-quote"]).to eq left_double_quotation
    end

    it "applies the pack's declared jis tradition without a document binding" do
      pack = YAML.safe_load(
        File.read(File.expand_path("../../lib/isodoc-yaml/i18n-ja.yaml",
                                   __dir__)),
      )["punct"]
      punct = IsoDoc::I18n.new("ja", "Jpan").get["punct"]
      # The jis overlay flips only the quote pairs; the reading comma and
      # every byte the profile does not carry stay as the pack wrote them.
      expect(punct["comma"]).to eq pack["comma"]
      expect(punct["open-quote"]).to eq [0x201C].pack("U")
      expect(punct["close-quote"]).to eq [0x201D].pack("U")
      expect(punct["semicolon"]).to eq Metanorma::HtmlEntities.new.decode(pack["semicolon"])
      expect(punct["em-dash"]).to eq pack["em-dash"]
      expect(punct).not_to include("binding")
    end

    it "leaves the en pack bytes untouched under the English profile" do
      bound = IsoDoc::I18n.new("en", "Latn",
                               punctuation: { profile: "eng-Latn" })
      unbound = IsoDoc::I18n.new("en", "Latn")
      expect(unbound.get["punct"]["open-nested-quote"]).to eq [0x2018].pack("U")
      expect(bound.get["punct"]).to eq unbound.get["punct"]
    end

    it "lets the document's own hash win over the binding" do
      c = IsoDoc::I18n.new("ja", "Jpan",
                           punctuation: { profile: "jpn-Jpan", variant: "jis" },
                           i18nhash: { "punct" => { "comma" => "X" } })
      expect(c.get["punct"]["comma"]).to eq "X"
    end

    it "carries document overrides through the loader" do
      c = IsoDoc::I18n.new("ja", "Jpan",
                           punctuation: { profile: "jpn-Jpan", variant: "jis",
                                          overrides: { "pause" => { "clause" => "X" } } })
      expect(c.get["punct"]["comma"]).to eq "X"
    end

    it "refuses an unknown variant loudly" do
      expect do
        IsoDoc::I18n.new("ja", "Jpan",
                         punctuation: { profile: "jpn-Jpan", variant: "nope" })
      end.to raise_error(Rhoella::Error, /no punctuation variant/)
    end
  end
end
