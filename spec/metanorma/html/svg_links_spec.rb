# frozen_string_literal: true

require "spec_helper"
require "cgi"

RSpec.describe Metanorma::Html::SvgLinks do
  let(:resolver) do
    Class.new do
      attr_reader :sourced, :asked

      def initialize
        @sourced = []
        @asked = []
      end

      def href_for(target, citation: false)
        @asked << [target, citation]
        target == "scope" ? "../clauses/1.html#scope" : nil
      end

      def unmapped_hotspot(target)
        (@unmapped ||= []) << target
      end

      def source_link(target)
        @sourced << target
      end
    end.new
  end

  it "leaves resource references of other elements untouched" do
    svg = '<svg><defs><path id="g" d="M0"/><linearGradient id="a" xlink:href="#b"/></defs>' \
          '<use href="#g"/><use xlink:href="#g"/><image href="data:image/png;base64,AAAA"/>' \
          '<filter id="f"><feImage href="#g"/></filter><text><textPath href="#g">x</textPath></text></svg>'
    expect(described_class.call(svg, resolver)).to eq(svg)
    expect(resolver.asked).to be_empty
    expect(resolver.sourced).to be_empty
  end

  it "rewrites the hyperlink of <a> and <a xlink:href>" do
    svg = '<svg><a href="#scope"><rect/></a><a xlink:href="#scope"><rect/></a><a href="#nowhere"><rect/></a></svg>'
    out = described_class.call(svg, resolver)
    expect(out).to include('<a href="../clauses/1.html#scope">', '<a xlink:href="../clauses/1.html#scope">')
    expect(out).to include("<a><rect/>")
  end

  it "keeps the relative file link of a <link> replacement and counts it" do
    svg = '<svg><a href="1"><rect/></a></svg>'
    out = described_class.call(svg, resolver, "1" => ["notes/x.html#top", :link])
    expect(out).to include('<a href="notes/x.html#top">')
    expect(resolver.sourced).to eq(["notes/x.html#top"])
    expect(resolver.asked).to be_empty
  end

  {
    "a target with no replacement element" => '<target href="q"/>',
    "a link replacement with an empty target" => '<target href="q"><link target=""/></target>',
    "a link replacement with a whitespace target" => '<target href="q"><link target="   "/></target>',
    "a link replacement with an encoded space target" => '<target href="q"><link target="&#32;"/></target>',
  }.each do |description, target|
    it "drops the hyperlink for #{description}" do
      svgmap = Metanorma::Document::Components::AncillaryBlocks::SvgmapElement
        .from_xml("<svgmap>#{target}</svgmap>")
      svg = '<svg><a href="q"><rect/></a></svg>'
      replacements = described_class.replacements(svgmap)

      expect(described_class.call(svg, resolver, replacements)).to eq("<svg><a><rect/></a></svg>")
      expect(resolver.sourced).to be_empty
    end
  end

  it "drops hotspot keys no svgmap target replaced and counts them apart from file links" do
    svg = '<svg><a href="7"><rect/></a><a href="12"><circle/></a><a href="unstructured_mesh"><path/></a>' \
          '<a href="notes/7b.html"><line/></a></svg>'
    out = described_class.call(svg, resolver, "12" => ["scope", :xref])
    expect(out).to eq('<svg><a><rect/></a><a href="../clauses/1.html#scope"><circle/></a><a><path/></a>' \
                      '<a href="notes/7b.html"><line/></a></svg>')
    expect(resolver.instance_variable_get(:@unmapped)).to eq(%w[7 unstructured_mesh])
    expect(resolver.sourced).to eq(["notes/7b.html"])
  end

  it "drops source-written blank hyperlinks without counting them as file links" do
    svg = '<svg><a href="  "><rect/></a><a href="&#9;"><circle/></a></svg>'

    expect(described_class.call(svg, resolver)).to eq("<svg><a><rect/></a><a><circle/></a></svg>")
    expect(resolver.sourced).to be_empty
  end

  it "routes an xref replacement and an eref replacement through the resolver" do
    svg = '<svg><a href="1"><rect/></a><a href="2"><rect/></a></svg>'
    described_class.call(svg, resolver, "1" => ["scope", :xref], "2" => ["Work:2019", :eref])
    expect(resolver.asked).to eq([["scope", false], ["Work:2019", true]])
  end

  it "drops links a browser would run, however the scheme is written" do
    [%(href="javascript:alert('x')"), %(href = "javascript:alert(1)"), %(href=" javascript:alert(1)"),
     %(href="java&#9;script:alert(1)"), %(href="java&Tab;script:alert(1)"), %(href="&#x6A;avascript:alert(1)"),
     %(href="\u0001javascript:alert(1)"), %(xlink:href="JaVaScRiPt:alert(1)"), %(href="data:text/html,x"),
     %(href='java\nscript:alert("x")'), %(svg:href="javascript:1")].each do |attribute|
      out = described_class.call("<svg><a #{attribute}><rect/></a></svg>", resolver)
      expect(out).not_to match(/script|data:/i), attribute
      expect(resolver.sourced).to be_empty, attribute
    end
  end

  it "reads attributes by name and quote, not by look" do
    svg = "<svg><a data-href=\"#scope\"><rect/></a><a href = \"#scope\"><rect/></a><!-- <a href=\"#scope\"> --><a title=\"a > b\" href='#scope'><rect/></a><a foo:href=\"#scope\" xmlns:foo=\"x\"><rect/></a><a href=#scope><rect/></a></svg>"
    out = described_class.call(svg, resolver)
    expect(out).to include('<a data-href="#scope">', '<!-- <a href="#scope"> -->')
    expect(out.scan('href = "../clauses/1.html#scope"').size).to eq(1)
    expect(out).to include(%(<a title="a > b" href="../clauses/1.html#scope">))
    expect(out).to include('foo:href="../clauses/1.html#scope"')
    expect(out.scan("../clauses/1.html#scope").size).to eq(4)
  end

  it "matches a replacement whose key holds a character reference, and guards its link target" do
    svg = '<svg><a href="a&amp;b"><rect/></a><a href="2"><rect/></a><a href="3"><rect/></a></svg>'
    out = described_class.call(svg, resolver, "a&b" => ["scope", :xref], "2" => [" javascript:alert(1)", :link],
                                              "3" => ["notes/x.html", :link])
    expect(out).to include('href="../clauses/1.html#scope"', 'href="notes/x.html"')
    expect(out).not_to include("javascript")
    expect(resolver.sourced).to eq(["notes/x.html"])
  end
end
