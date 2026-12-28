# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "inline formatting" do
  let(:adoc) do
    paragraph = <<~XML
      <p id="_p">Text <strong>bold</strong> and <em>em</em> and <tt>mono</tt>
      and <sub>sub</sub> and <sup>sup</sup> and <underline>under</underline>
      and <strike>strike</strike> and <smallcap>Small</smallcap>.</p>
    XML
    adoc_for(clause_body(paragraph))
  end

  it "renders strong and em as constrained emphasis" do
    expect(adoc).to include("Text *bold* and _em_ and")
  end

  it "renders monospaced text" do
    expect(adoc).to include("`mono`")
  end

  it "renders subscript and superscript" do
    expect(adoc).to include("~sub~")
    expect(adoc).to include("^sup^")
  end

  it "renders underline and strikethrough roles" do
    expect(adoc).to include("[.underline]#under#")
    expect(adoc).to include("[.line-through]#strike#")
  end

  it "renders small caps as the smallcap role" do
    expect(adoc).to include("[smallcap]#Small#")
  end

  it "renders links with their label" do
    link = <<~XML
      <p>See <link target="https://example.com">Example</link>.</p>
    XML
    adoc = adoc_for(clause_body(link))
    expect(adoc).to include("https://example.com[Example]")
  end

  it "renders internal cross-references with their label" do
    xrefs = <<~XML
      <p>See <xref target="_scope">Clause 1</xref> and
      <xref target="_other"/>.</p>
    XML
    adoc = adoc_for(clause_body(xrefs))
    expect(adoc).to include("<<_scope,Clause 1>>")
    expect(adoc).to include("<<_other>>")
  end

  it "renders footnote references with their text" do
    adoc = adoc_for(clause_body(
                      '<p>Text<fn id="_fn1"><p>A footnote.</p></fn> after.</p>',
                    ))
    expect(adoc).to include("footnote:_fn1[A footnote.]")
  end

  it "renders an inline stem as an asciimath macro" do
    adoc = adoc_for(clause_body(
                      '<p>Formula <stem type="AsciiMath">x+1</stem> here.</p>',
                    ))
    expect(adoc).to include("asciimath:[x+1]")
  end

  it "renders a hard line break" do
    adoc = adoc_for(clause_body("<p>Line one<br/>line two.</p>"))
    expect(adoc).to include("Line one +\nline two.")
  end
end
