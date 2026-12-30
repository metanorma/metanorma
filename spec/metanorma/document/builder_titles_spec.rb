# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe "Metanorma::Document::Builder section titles" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def first_clause(root)
    root.sections.clause.first
  end

  it "substitutes a document attribute in a section title" do
    root = build_source(<<~ADOC)
      = Example
      :product: Widget

      == Scope for {product}

      Text.
    ADOC

    expect(first_clause(root).title.text.join).to eq("Scope for Widget")
  end

  it "substitutes a self-closing document attribute with an empty value" do
    root = build_source(<<~ADOC)
      = Example
      :empty-marker:
      :blank:

      == A{empty-marker}B{blank}C

      Text.
    ADOC

    expect(first_clause(root).title.text.join).to eq("ABC")
  end

  it "substitutes AsciiDoc built-in attributes in a section title" do
    root = build_source(<<~ADOC)
      = Example

      == A{sp}B{empty}C

      Text.
    ADOC

    expect(first_clause(root).title.text.join).to eq("A BC")
  end

  it "omits a section whose title is a blank attribute reference" do
    root = build_source(<<~ADOC)
      = Example
      :blank:

      == {blank}

      Text.
    ADOC

    clause = first_clause(root)

    expect(clause.title).to be_nil
    expect(clause.paragraphs.first.text.join).to eq("Text.")
  end

  it "leaves an unknown attribute reference as written" do
    root = build_source(<<~ADOC)
      = Example

      == Unknown {missing} reference

      Text.
    ADOC

    expect(first_clause(root).title.text.join)
      .to eq("Unknown {missing} reference")
  end
end
