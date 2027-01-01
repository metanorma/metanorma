# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder list comment splitting" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def lists(markup)
    root = build_source("= Example\n\n== Clause\n\n#{markup}\n")
    clause = root.sections.clause.first
    Array(clause.ordered_lists) + Array(clause.unordered_lists)
  end

  it "keeps a list split by a blank-line-flanked comment as one list" do
    result = lists(<<~ADOC)
      Intro sentence:

      . first

      // a comment between bullets

      . second
    ADOC

    expect(result.size).to eq(1)
    texts = result.first.listitem.map do |li|
      li.paragraphs.first.text.join.strip
    end
    expect(texts).to eq(%w(first second))
  end

  it "keeps unordered list fragments split by a comment as one list" do
    result = lists(<<~ADOC)
      Intro sentence:

      * first

      // a comment between bullets

      * second
    ADOC

    expect(result.size).to eq(1)
    texts = result.first.listitem.map do |li|
      li.paragraphs.first.text.join.strip
    end
    expect(texts).to eq(%w(first second))
  end

  it "keeps an explicitly restarted list separate" do
    result = lists(<<~ADOC)
      Intro sentence:

      . first

      [start=5]
      . second
    ADOC

    expect(result.size).to eq(2)
  end

  it "keeps a differently styled list separate" do
    result = lists(<<~ADOC)
      Intro sentence:

      . first

      [loweralpha]
      . second
    ADOC

    expect(result.size).to eq(2)
  end
end
