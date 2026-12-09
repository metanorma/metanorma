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
    expect(out).to include("<a ><rect/>")
  end

  it "keeps the relative file link of a <link> replacement and counts it" do
    svg = '<svg><a href="1"><rect/></a></svg>'
    out = described_class.call(svg, resolver, "1" => ["notes/x.html#top", :link])
    expect(out).to include('<a href="notes/x.html#top">')
    expect(resolver.sourced).to eq(["notes/x.html#top"])
    expect(resolver.asked).to be_empty
  end

  it "routes an xref replacement and an eref replacement through the resolver" do
    svg = '<svg><a href="1"><rect/></a><a href="2"><rect/></a></svg>'
    described_class.call(svg, resolver, "1" => ["scope", :xref], "2" => ["Work:2019", :eref])
    expect(resolver.asked).to eq([["scope", false], ["Work:2019", true]])
  end
end
