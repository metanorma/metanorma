require "spec_helper"

RSpec.describe "organization logo alt text" do
  it "parses the alt text of a sponsor logo document attribute" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :docnumber: 1000
      :publisher: PDF Association
      :sponsor: Adobe
      :sponsor_logo: images/adobe_logo.png["Adobe logo alt-text"]
    INPUT

    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    logo = xml.at("//xmlns:contributor[xmlns:role/@type='enabler']" \
                  "/xmlns:organization/xmlns:logo/xmlns:image")

    expect(logo["src"]).to eq("images/adobe_logo.png")
    expect(logo["mimetype"]).to eq("image/png")
    expect(logo["alt"]).to eq("Adobe logo alt-text")
  end

  it "leaves a bare logo path without alt text unchanged" do
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :docnumber: 1000
      :publisher: PDF Association
      :sponsor: Adobe
      :sponsor_logo: images/adobe_logo.png
    INPUT

    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    logo = xml.at("//xmlns:contributor[xmlns:role/@type='enabler']" \
                  "/xmlns:organization/xmlns:logo/xmlns:image")

    expect(logo["src"]).to eq("images/adobe_logo.png")
    expect(logo["alt"]).to be_nil
  end
end
