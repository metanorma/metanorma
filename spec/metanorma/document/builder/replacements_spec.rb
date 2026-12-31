# frozen_string_literal: true

require_relative "../../../spec_helper"

RSpec.describe Metanorma::Document::Builder::Source::AsciiDoc::Replacements do
  def apply(text)
    described_class.apply(text)
  end

  it "returns nil and empty text unchanged" do
    expect(apply(nil)).to be_nil
    expect(apply("")).to eq("")
  end

  it "substitutes copyright and trademark signs" do
    expect(apply("(C) 2026 (R) ACME (TM)"))
      .to eq("\u00a9 2026 \u00ae ACME \u2122")
  end

  it "substitutes spaced and unspaced em dashes" do
    expect(apply("foo -- bar")).to eq("foo\u2009\u2014\u2009bar")
    expect(apply("foo--bar")).to eq("foo\u2014\u200bbar")
  end

  it "substitutes the ellipsis" do
    expect(apply("wait...")).to eq("wait\u2026\u200b")
  end

  it "substitutes the right single quote and in-word apostrophe" do
    expect(apply("it's")).to eq("it\u2019s")
    expect(apply("`'")).to eq("\u2019")
  end

  it "substitutes arrows" do
    expect(apply("-> => <- <="))
      .to eq("\u2192 \u21d2 \u2190 \u21d0")
  end

  it "restores authored entities and decodes special characters" do
    expect(apply("&#x2022; and &amp; and <tag>"))
      .to eq("\u2022 and & and <tag>")
  end

  it "keeps the backslash escape by removing the backslash" do
    expect(apply("\\(C)")).to eq("(C)")
    expect(apply("\\--")).to eq("--")
  end
end
