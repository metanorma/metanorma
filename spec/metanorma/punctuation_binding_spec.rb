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
end
