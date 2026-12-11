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

  it "leaves the pack bytes alone without the attributes" do
    punct = converted_i18n("")
    expect(punct["comma"]).to eq [0xFF0C].pack("U")
    expect(punct["open-quote"]).to eq [0x300C].pack("U")
  end
end
