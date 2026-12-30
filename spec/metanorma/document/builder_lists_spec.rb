# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder lists" do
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

  it "leaves an unstyled ordered list without a type" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      . one
      . two
    ADOC

    list = first_list(root, :ol)
    expect(list.type).to be_nil
    expect(list.class_attr).to be_nil
  end

  it "carries a declared ordered-list style as the legacy type" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      [loweralpha]
      . one
      . two
    ADOC

    expect(first_list(root, :ol).type).to eq("alphabet")
  end

  it "carries a role shorthand as the list class" do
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
