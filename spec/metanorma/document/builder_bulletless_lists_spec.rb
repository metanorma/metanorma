# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder bulletless lists" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_list(root, kind)
    clause = root.sections.clause.first
    kind == :ol ? clause.ordered_lists.first : clause.unordered_lists.first
  end

  {
    "unordered [.nobullet]" => ['[.nobullet]', "* one\n* two", :ul, "nobullet"],
    "ordered [.nobullet]" => ["[.nobullet]", ". one\n. two", :ol, "nobullet"],
    "unordered [.no-bullet]" => ["[.no-bullet]", "* one\n* two", :ul, "no-bullet"],
    "ordered [.no-bullet]" => ["[.no-bullet]", ". one\n. two", :ol, "no-bullet"],
    'unordered [options="no-bullet"]' =>
      ['[options="no-bullet"]', "* one\n* two", :ul, "no-bullet"],
    'ordered [options="no-bullet"]' =>
      ['[options="no-bullet"]', ". one\n. two", :ol, "no-bullet"],
    'unordered [role="nobullet"]' =>
      ['[role="nobullet"]', "* one\n* two", :ul, "nobullet"],
    'ordered [role="nobullet"]' =>
      ['[role="nobullet"]', ". one\n. two", :ol, "nobullet"],
    "ordered [none]" => ["[none]", ". one\n. two", :ol, "none"],
    "unordered [none]" => ["[none]", "* one\n* two", :ul, "none"],
    'unordered [type="none"]' =>
      ['[type="none"]', "* one\n* two", :ul, "none"],
    "ordered [%no-bullet]" => ["[%no-bullet]", ". one\n. two", :ol,
                               "no-bullet"],
  }.each do |name, (attribute, items, kind, expected)|
    it "maps #{name} to list type #{expected}" do
      root = build_source("= Example\n\n== Clause\n\n#{attribute}\n#{items}\n")
      list = first_list(root, kind)

      expect(list.type).to eq(expected)
      expect(list.class_attr).to be_nil if kind == :ol
    end
  end

  it "renders the bulletless type in the semantic XML" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [.nobullet]
      * one
      * two
    ADOC
    ul = moxml_tree(root.to_xml).at("//xmlns:ul")

    expect(ul["type"]).to eq("nobullet")
  end

  it "keeps an ordinary role shorthand as the list class" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [.steps]
      . one
      . two
    ADOC
    list = first_list(root, :ol)

    expect(list.type).to be_nil
    expect(list.class_attr).to eq("steps")
  end
end
