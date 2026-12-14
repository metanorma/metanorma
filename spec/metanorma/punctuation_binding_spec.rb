require "spec_helper"

RSpec.describe Metanorma::Standoc::Converter do
  def converted_i18n(attributes)
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :no-pdf:
      :language: ja
      :script: Jpan
      #{attributes}
    INPUT
    doc = Asciidoctor.load(input, *OPTIONS)
    doc.convert
    doc.converter.i18n.punct
  end


  def converted_i18n_lang(lang, script, attributes)
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :no-pdf:
      :language: #{lang}
      :script: #{script}
      #{attributes}
    INPUT
    doc = Asciidoctor.load(input, *OPTIONS)
    doc.convert
    doc.converter.i18n.punct
  end

  it "reads the punctuation binding from document attributes" do
    punct = converted_i18n(<<~ATTRS)
      :punctuation-profile: jpn-Jpan
      :punctuation-variant: koumbun
    ATTRS
    expect(punct["comma"]).to eq [0x3001].pack("U")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
    expect(punct["open-nested-quote"]).to eq [0x300E].pack("U")
  end

  it "applies the pack's declared tradition without document attributes" do
    punct = converted_i18n("")
    # The ja pack declares jis-2019 (variant: jis): the reading comma stays
    # ，and the quotes take the jis double forms.
    expect(punct["comma"]).to eq [0xFF0C].pack("U")
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct).not_to include("binding")
  end

  it "does not leak a pack binding declaration into the punct table" do
    punct = converted_i18n("")
    expect(punct).not_to include("binding")
  end

  it "resolves a pack-declared binding when the document carries none" do
    i18n = IsoDoc::I18n.new("ja", "Jpan", i18nhash: {
      "punct" => { "binding" => { "profile" => "jpn-Jpan", "variant" => "jis" } },
    })
    punct = i18n.get["punct"]
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct["close-quote"]).to eq [0x201D].pack("U")
    expect(punct["comma"]).to eq [0xFF0C].pack("U")
    expect(punct).not_to include("binding")
  end

  it "lets the document binding win over the pack declaration" do
    i18n = IsoDoc::I18n.new(
      "ja", "Jpan",
      punctuation: { profile: "jpn-Jpan", variant: "koumbun" },
      i18nhash: { "punct" => { "binding" => { "profile" => "jpn-Jpan",
                                              "variant" => "jis" } } },
    )
    punct = i18n.get["punct"]
    expect(punct["comma"]).to eq [0x3001].pack("U")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
  end

  it "lets a layer's own punct bytes win over that layer's binding" do
    i18n = IsoDoc::I18n.new("ja", "Jpan", i18nhash: {
      "punct" => {
        "binding" => { "profile" => "jpn-Jpan", "variant" => "jis" },
        "open-quote" => "Q",
      },
    })
    punct = i18n.get["punct"]
    expect(punct["open-quote"]).to eq "Q"
    expect(punct).not_to include("binding")
  end

  it "warns loudly when a binding rides the document HTML converter path" do
    converter = Metanorma::Core::DocumentHtmlConverter.new(:standoc)
    expect do
      Metanorma::Core::Isodoc.init(
        converter, lang: "ja", script: "Jpan",
                   punctuation: { profile: "jpn-Jpan", variant: "jis" },
      )
    end.to output(/punctuation binding \(jpn-Jpan\/jis\) is not yet applied/).to_stdout
    expect(converter.options).not_to have_key(:punctuation)
  end

  it "resolves Fluent punct term references dynamically through Rhoella::Bundle" do
    default_ja = IsoDoc::I18n.new("ja", "Jpan")
    expect(default_ja.get["multiple_and"]).to eq "%1<enum-comma>，</enum-comma>%2"

    overridden = IsoDoc::I18n.new("ja", "Jpan",
                                  i18nhash: { "punct" => { "enum-comma" => "、" } })
    expect(overridden.get["multiple_and"]).to eq "%1<enum-comma>、</enum-comma>%2"
    expect(overridden.boolean_conj(%w[a b c], "and"))
      .to eq "a<enum-comma>、</enum-comma>b<enum-comma>、</enum-comma>c"

    zh = IsoDoc::I18n.new("zh", "Hans")
    expect(zh.get["multiple_and"]).to eq "%1<enum-comma>、</enum-comma><conn>和</conn>%2"
  end

  it "declares every pack binding whose rhoella profile is available" do
    declared = {
      "en" => ["eng-Latn", nil], "de" => ["deu-Latn", nil],
      "es" => ["spa-Latn", nil], "fr" => ["fra-Latn", nil],
      "ru" => ["rus-Cyrl", nil], "ja" => ["jpn-Jpan", "jis"],
      "zh-Hans" => ["zho-Hans", nil], "zh-Hant" => ["zho-Hant-TW", nil],
    }
    declared.each do |pack, (profile, variant)|
      y = YAML.safe_load(
        File.read(File.expand_path("../../lib/isodoc-yaml/i18n-#{pack}.yaml",
                                   __dir__)),
      )
      expect(y.dig("punct", "binding")).to eq({ "profile" => profile,
                                                "variant" => variant }.compact)
    end
    # ara-Arab marks need review; rhoella ships no Korean profile — these
    # two packs stay hand-carried and must declare no binding.
    %w[ar ko].each do |pack|
      y = YAML.safe_load(
        File.read(File.expand_path("../../lib/isodoc-yaml/i18n-#{pack}.yaml",
                                   __dir__)),
      )
      expect(y.dig("punct", "binding")).to be_nil
    end
  end

  it "derives the region binding: zh-HK admits the HK-only variant (outer and nested quotes)" do
    punct = converted_i18n_lang("zh", "Hant",
                                ":locale: zh-HK\n:punctuation-variant: english_influenced")
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct["close-quote"]).to eq [0x201D].pack("U")
    expect(punct["open-nested-quote"]).to eq [0x2018].pack("U")
    expect(punct["close-nested-quote"]).to eq [0x2019].pack("U")
  end

  it "derives the region binding from a bare ISO 3166-1 :locale: HK" do
    punct = converted_i18n_lang("zh", "Hant",
                                ":locale: HK\n:punctuation-variant: english_influenced")
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct["open-nested-quote"]).to eq [0x2018].pack("U")
  end

  it "derives the region binding from a regionful :language: zh-TW without :script:" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :no-pdf:
      :language: zh-TW
    INPUT
    doc = Asciidoctor.load(input, *OPTIONS)
    doc.convert
    expect(doc.converter.i18n.punct["open-quote"]).to eq [0x300C].pack("U")
    expect(doc.converter.i18n.get["source"]).to eq "來源"
  end

  it "composes a bare :punctuation-variant: with the pack's declared profile" do
    punct = converted_i18n(":punctuation-variant: koumbun")
    expect(punct["comma"]).to eq [0x3001].pack("U")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
  end

  it "keeps the region identity strict: the HK-only variant on zh-TW is a loud miss" do
    expect do
      converted_i18n_lang("zh", "Hant",
                          ":locale: zh-TW\n:punctuation-variant: english_influenced")
    end.to raise_error(Rhoella::Error)
  end

  it "leaves a regionless zh-Hant document on the pack's binding" do
    punct = converted_i18n_lang("zh", "Hant", "")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
  end

  it "reads comma via rhoella pause.roles.reading_comma across scripts" do
    expect(converted_i18n_lang("en", "Latn", "")["comma"]).to eq ","
    expect(converted_i18n_lang("ja", "Jpan", "")["comma"]).to eq [0xFF0C].pack("U")
    expect(converted_i18n_lang("zh", "Hant", "")["comma"]).to eq [0xFF0C].pack("U")
  end
end
