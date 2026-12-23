# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::HtmlEntities do
  subject(:coder) { described_class.new }

  # Outputs recorded from the htmlentities gem (xhtml1 flavor) before it was
  # removed from the dependency set: the codec must stay byte-compatible.
  ENCODED_GOLDEN = [
    ["plain ascii", [], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [], "café &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; — em dash ©℗"],
    ["a < b && c > d", [], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [], "émoji 🎛 and ελληνικά"],
    ["plain ascii", [:basic], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:basic], "café &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; — em dash ©℗"],
    ["a < b && c > d", [:basic], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:basic], "émoji 🎛 and ελληνικά"],
    ["plain ascii", [:basic, :named], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:basic, :named], "caf&eacute; &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; &mdash; em dash &copy;℗"],
    ["a < b && c > d", [:basic, :named], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:basic, :named], "&eacute;moji 🎛 and &epsilon;&lambda;&lambda;&eta;&nu;&iota;&kappa;ά"],
    ["plain ascii", [:basic, :decimal], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:basic, :decimal], "caf&#233; &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; &#8212; em dash &#169;&#8471;"],
    ["a < b && c > d", [:basic, :decimal], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:basic, :decimal], "&#233;moji &#127899; and &#949;&#955;&#955;&#951;&#957;&#953;&#954;&#940;"],
    ["plain ascii", [:basic, :hexadecimal], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:basic, :hexadecimal], "caf&#xe9; &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; &#x2014; em dash &#xa9;&#x2117;"],
    ["a < b && c > d", [:basic, :hexadecimal], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:basic, :hexadecimal], "&#xe9;moji &#x1f39b; and &#x3b5;&#x3bb;&#x3bb;&#x3b7;&#x3bd;&#x3b9;&#x3ba;&#x3ac;"],
    ["plain ascii", [:named, :decimal], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:named, :decimal], "caf&eacute; &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; &mdash; em dash &copy;&#8471;"],
    ["a < b && c > d", [:named, :decimal], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:named, :decimal], "&eacute;moji &#127899; and &epsilon;&lambda;&lambda;&eta;&nu;&iota;&kappa;&#940;"],
    ["plain ascii", [:hexadecimal, :basic], "plain ascii"],
    ["café <tag> & 'quote' \"double\" — em dash ©℗", [:hexadecimal, :basic], "caf&#xe9; &lt;tag&gt; &amp; &apos;quote&apos; &quot;double&quot; &#x2014; em dash &#xa9;&#x2117;"],
    ["a < b && c > d", [:hexadecimal, :basic], "a &lt; b &amp;&amp; c &gt; d"],
    ["émoji 🎛 and ελληνικά", [:hexadecimal, :basic], "&#xe9;moji &#x1f39b; and &#x3b5;&#x3bb;&#x3bb;&#x3b7;&#x3bd;&#x3b9;&#x3ba;&#x3ac;"],
  ].freeze

  it "matches the recorded htmlentities (xhtml1) output for every instruction set" do
    ENCODED_GOLDEN.each do |sample, set, expected|
      expect(coder.encode(sample, *set)).to eq(expected)
    end
  end

  it "rejects invalid instructions like htmlentities" do
    expect { coder.encode("x", :bogus) }
      .to raise_error(Metanorma::HtmlEntities::InstructionError)
    expect { coder.encode("x", :decimal, :hexadecimal) }
      .to raise_error(Metanorma::HtmlEntities::InstructionError)
  end

  it "keeps producing stable output across repeated encodes" do
    sample = "café <tag> & 'quote' — ©"
    first = coder.encode(sample, :basic, :hexadecimal)
    expect(Array.new(100) { coder.encode(sample, :basic, :hexadecimal) }
      .uniq).to eq([first])
  end

  it "decodes named, decimal and hexadecimal entities" do
    expect(coder.decode("&amp; &lt; &gt; &quot; &apos; &#65; &#x61;"))
      .to eq("& < > \" ' A a")
    expect(coder.decode("&bogus; &amp;")).to eq("&bogus; &")
  end

  it "is usable from a non-main Ractor" do
    r = Ractor.new do
      [Metanorma::HtmlEntities.new.decode("&amp;"),
       Metanorma::HtmlEntities.new.encode("a<b", :basic)]
    end
    expect(r.value).to eq(["&", "a&lt;b"])
  end
end
