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
    i18n = Metanorma::I18n.new("ja", "Jpan", i18nhash: {
      "punct" => { "binding" => { "profile" => "jpn-Jpan", "variant" => "jis" } },
    })
    punct = i18n.get["punct"]
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct["close-quote"]).to eq [0x201D].pack("U")
    expect(punct["comma"]).to eq [0xFF0C].pack("U")
    expect(punct).not_to include("binding")
  end

  it "lets the document binding win over the pack declaration" do
    i18n = Metanorma::I18n.new(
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
    i18n = Metanorma::I18n.new("ja", "Jpan", i18nhash: {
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
    default_ja = Metanorma::I18n.new("ja", "Jpan")
    # metanorma#1693: the ja enumeration separator follows the jis role
    # (the 中点), and the term resolves from the bound punct table.
    expect(default_ja.get["multiple_and"]).to eq "%1<enum-comma>・</enum-comma>%2"

    overridden = Metanorma::I18n.new("ja", "Jpan",
                                  i18nhash: { "punct" => { "enum-comma" => "、" } })
    expect(overridden.get["multiple_and"]).to eq "%1<enum-comma>、</enum-comma>%2"
    expect(overridden.boolean_conj(%w[a b c], "and"))
      .to eq "a<enum-comma>、</enum-comma>b<enum-comma>、</enum-comma>c"

    zh = Metanorma::I18n.new("zh", "Hans")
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
        File.read(File.expand_path("../../lib/metanorma/i18n-yaml/i18n-#{pack}.yaml",
                                   __dir__)),
      )
      expect(y.dig("punct", "binding")).to eq({ "profile" => profile,
                                                "variant" => variant }.compact)
    end
    # ara-Arab marks need review; rhoella ships no Korean profile — these
    # two packs stay hand-carried and must declare no binding.
    %w[ar ko].each do |pack|
      y = YAML.safe_load(
        File.read(File.expand_path("../../lib/metanorma/i18n-yaml/i18n-#{pack}.yaml",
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

  # metanorma#1706: :punctuation-forms: names the style-level choices
  # among the forms a profile admits; :punctuation-overrides: is the
  # document tier above them. Both ride rhoella's overrides tier.

  it "selects a named form through :punctuation-forms:" do
    # the TW handbook carries the corner quote form alone; curly is the
    # HK-admitted alternative
    punct = converted_i18n_lang("zh", "Hant", ":punctuation-forms: quote=corner")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
    expect(punct["open-nested-quote"]).to eq [0x300E].pack("U")

    hk = converted_i18n_lang("zh", "Hant",
                             ":locale: zh-HK
:punctuation-forms: quote=curly")
    expect(hk["open-quote"]).to eq [0x201C].pack("U")
    expect(hk["open-nested-quote"]).to eq [0x2018].pack("U")
  end

  it "refuses a form the profile does not carry" do
    expect do
      converted_i18n_lang("zh", "Hant", ":punctuation-forms: quote=curly")
    end.to raise_error(Rhoella::Error, /names no form the profile carries/)
  end

  it "selects the moe dash-pair parenthetical form on zh-Hant" do
    punct = converted_i18n_lang("zh", "Hant",
                                ":punctuation-forms: parenthetical=dash_pair")
    expect(punct["open-paren"]).to eq [0x2500, 0x2500].pack("U*")
  end

  it "composes :punctuation-overrides: with the derived region profile" do
    punct = converted_i18n_lang("zh", "Hant",
                                ":locale: zh-HK
:punctuation-overrides: quote=curly")
    expect(punct["open-quote"]).to eq [0x201C].pack("U")
    expect(punct["open-nested-quote"]).to eq [0x2018].pack("U")
  end

  it "fails loudly when a form names no form the profile carries" do
    expect do
      converted_i18n_lang("zh", "Hant", ":punctuation-forms: quote=prose")
    end.to raise_error(Rhoella::Error, /names no form the profile carries/)
  end

  it "fails loudly when a form names no construct" do
    expect do
      converted_i18n_lang("ja", "Jpan", ":punctuation-overrides: bogus=x")
    end.to raise_error(Rhoella::Error, /names no construct/)
  end

  it "lets the document tier win over the style tier" do
    punct = converted_i18n_lang("zh", "Hant",
                                ":punctuation-forms: quote=curly\n:punctuation-overrides: quote=corner")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
  end

  it "keeps documents without the attributes byte-identical" do
    plain = converted_i18n_lang("zh", "Hant", "")
    forms = converted_i18n_lang("zh", "Hant", ":punctuation-forms: ")
    expect(forms).to eq plain
  end
end
