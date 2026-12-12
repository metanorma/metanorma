# frozen_string_literal: true

require "spec_helper"

RSpec.describe IsoDoc::HtmlConvert do
  def converter
    described_class.new({}).tap do |conv|
      conv.convert_init(
        '<iso-standard xmlns="http://riboseinc.com/isoxml"><bibdata>' \
        '<language>en</language><script>Latn</script></bibdata>' \
        "<sections><clause id='c' displayorder='1'><title>1</title><p>x</p>" \
        "</clause></sections></iso-standard>",
        "test",
        true,
      )
    end
  end

  def stem_node(children)
    doc = Nokogiri::XML(
      '<stem xmlns="http://riboseinc.com/isoxml" type="MathML">' \
      "#{children}</stem>",
    )
    doc.root
  end

  it "reads the stem's MathML from its semx wrapper and drops sibling asciimath" do
    conv = converter
    node = stem_node(
      '<semx element="stem" source="_s">' \
      '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math>' \
      "</semx><asciimath>x</asciimath>",
    )
    expect(conv.stem_content_node(node)).to equal(node.element_children.first)

    children, text_only = conv.mathml_parse(node)
    expect(text_only).to be(false)
    expect(children.map(&:name)).to eq(["semx"])
    expect(node.xpath(".//asciimath")).to be_empty
  end

  it "falls back to the stem itself when no semx wrapper is present" do
    conv = converter
    node = stem_node("<math xmlns='http://www.w3.org/1998/Math/MathML'><mn>1</mn></math>")
    expect(conv.stem_content_node(node)).to equal(node)

    children, text_only = conv.mathml_parse(node)
    expect(text_only).to be(false)
    expect(children.first.name).to eq("math")
  end

  it "strips the namespace from br inside a stem" do
    conv = converter
    node = stem_node("<math xmlns='http://www.w3.org/1998/Math/MathML'><mi>a</mi></math><br/>")
    conv.mathml_parse(node)
    br = node.element_children.find { |e| e.name == "br" }
    expect(br.namespace).to be_nil
  end

  it "decodes entities in attribute values and leaves entity-free values untouched" do
    conv = converter
    plain = { id: "x1", class: "stem" }
    expect(conv.attr_code(plain)).to eq(plain)
    expect(conv.attr_code(id: "a&amp;b", valign: "top", style: nil))
      .to eq(id: "a&b", valign: "top")
  end
end
