# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/document"

RSpec.describe "Metanorma::Document::Builder::Source.parse_inline" do
  let(:source_class) { Metanorma::Document::Builder::Source }

  def shape(node)
    case node
    when Array
      node.map { |child| shape(child) }
    when String, Symbol, Numeric, nil, true, false
      node
    when Ceradoc::CoreModel::Base
      fields = {}
      %i[text content target stem_type].each do |accessor|
        next unless node.respond_to?(accessor)

        value = node.public_send(accessor)
        fields[accessor] = value unless value.nil? || value.to_s.empty?
      end
      [node.class.name, fields,
       node.respond_to?(:children) ? shape(Array(node.children)) : nil]
    else
      node.class.name
    end
  end

  def full(document)
    full = source_class.parse(document, format: :asciidoc)
    shape(Array(full.children))
  end

  def inline(document)
    shape(Array(source_class.parse_inline(document).children))
  end

  it "parses inline markup to the same model as the paired front end" do
    [
      "**bold** and _italic_ with `code`",
      "stem:[x^2] and footnote:[note]",
      "a term with [.red]#role span# text",
      "high^super^ and ~sub~",
      "see <<target>> and <<other,display text>>",
      "<<target,target>> and <<target, >>",
    ].each do |text|
      expect(inline(text)).to eq(full(text))
    end
  end

  it "parses a wrapped multi-paragraph cell body like the paired front end" do
    text = "First paragraph with *bold* text.\n\n" \
           "Initial value: 100 (normal width)."
    expect(inline(text)).to eq(full(text))
  end

  it "reproduces the plain cell text runs" do
    core = source_class.parse_inline("A plain cell")
    paragraph = core.children.first
    expect(paragraph).to be_a(Ceradoc::CoreModel::ParagraphBlock)
    expect(paragraph.children.map(&:text)).to eq(["A plain cell"])
  end
end
