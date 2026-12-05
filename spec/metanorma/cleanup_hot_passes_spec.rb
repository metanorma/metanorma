# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Cleanup do
  def build_cleanup
    conv = Metanorma::Standoc::Converter.new(:standoc, {})
    conv.init(
      Asciidoctor.load("= Title\n:docfile: test.adoc\n:novalid:\n\nHi\n",
                       backend: :standoc, header_footer: true),
    )
    described_class.new(conv)
  end

  describe "#nested_strip_element?" do
    it "counts a namespace-less descendant strip element, not the block itself" do
      cleanup = build_cleanup
      leaf = Nokogiri::XML("<td><p>a</p></td>").root.at("p")
      expect(cleanup.nested_strip_element?(leaf)).to be(false)
      expect(cleanup.nested_strip_element?(leaf.parent)).to be(true)
    end

    it "ignores namespaced namesakes, as an unprefixed XPath name test does" do
      cleanup = build_cleanup
      doc = Nokogiri::XML(
        '<td><stem><math xmlns="http://www.w3.org/1998/Math/MathML">' \
        "<annotation>x</annotation></math></stem>" \
        '<svg xmlns="http://www.w3.org/2000/svg"><title>t</title></svg>' \
        "<annotation>a</annotation></td>",
      )
      td = doc.root
      nested = td.element_children.last
      expect(cleanup.nested_strip_element?(nested)).to be(false)
      expect(cleanup.nested_strip_element?(td)).to be(true)
    end
  end

  describe "linebreak and smart-quote passes" do
    it "strips line breaks in the inner block and leaves the outer block's" do
      cleanup = build_cleanup
      doc = Nokogiri::XML(
        "<metanorma><sections><clause><p>a\nb<p>c\nd</p>e\nf</p>" \
        "</clause></sections></metanorma>",
      )
      cleanup.linebreak_cleanup(doc)
      texts = doc.xpath("//p").map(&:text)
      expect(texts.last).to eq("c d")
      expect(texts.first).to include("\n")
    end

    it "smart-quotes outside ignored elements only" do
      cleanup = build_cleanup
      doc = Nokogiri::XML(
        "<metanorma><sections><clause><p>\"a\" -- b</p><stem>\"x\"</stem>" \
        "<sourcecode>\"y\"</sourcecode></clause></sections></metanorma>",
      )
      cleanup.smartquotes_cleanup(doc)
      # the em dash is set off by thin spaces
      expect(doc.at("p").text.tr(" ", " ")).to eq("“a” — b")
      expect(doc.at("stem").text).to eq("\"x\"")
      expect(doc.at("sourcecode").text).to eq("\"y\"")
    end
  end

  describe "#asciimath_to_mathml" do
    it "parses an identical formula once and keys block and inline forms apart" do
      cleanup = build_cleanup
      first = cleanup.asciimath_to_mathml("x^2", nil, {})
      again = cleanup.asciimath_to_mathml("x^2", nil, {})
      block = cleanup.asciimath_to_mathml("x^2", "true", {})

      expect(again).to equal(first)
      expect(first).to be_frozen
      expect(block).not_to equal(first)
      expect(first).to include("<math")
      expect(first.delete(" ")).to eq(
        Plurimath::Math.parse("x^2", "asciimath").to_mathml(display_style: nil)
          .gsub(Metanorma::Standoc::Maths::XML_NS_DECL, "").delete(" "),
      )
    end
  end
end
