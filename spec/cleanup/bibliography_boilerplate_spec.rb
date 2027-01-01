require "spec_helper"

RSpec.describe "bibliography boilerplate blocks" do
  it "leaves a non-normative bibliography boilerplate as a paragraph" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography,normative=false]
      == Bibliography

      [.boilerplate]
      --
      The PDF Association provides https://pdfa.org/sponsored-standards/[sponsored editions of many ISO standards] for no-cost.
      --
    INPUT

    output = Asciidoctor.convert(input, *OPTIONS)
    xml = Nokogiri::XML(output)

    expect(xml.xpath("//xmlns:bibliography//xmlns:note[@type='boilerplate']"))
      .to be_empty
    expect(xml.xpath("//xmlns:bibliography//xmlns:references/xmlns:p").map(&:text))
      .to include(a_string_including("The PDF Association provides"))

    pres = IsoDoc::PresentationXMLConvert.new(semanticxmlinsert: "false")
      .convert("test", output, true)
    expect(Nokogiri::XML(pres).xpath("//xmlns:note[@type='boilerplate']"))
      .to be_empty
  end
end
