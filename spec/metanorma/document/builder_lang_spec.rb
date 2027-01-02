# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder lang macro" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  def semantic_xml(root)
    root.to_xml(declaration: true, encoding: "UTF-8",
                escape_entities: true, indent: 0)
  end

  def presentation_xml(semantic)
    Metanorma::Standoc::PresentationXMLConvert
      .new(semanticxmlinsert: "false")
      .convert("test", semantic, true)
  end

  it "builds language-tagged spans for lang macros in prose" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A lang:fr[Commission Internationale] and lang:zh-Hant[漢字] end.
    ADOC
    semantic = semantic_xml(root)

    expect(semantic).to include(
      '<span lang="fr">Commission Internationale</span>',
    )
    expect(semantic).to include(
      '<span lang="zh" script="Hant">漢字</span>',
    )

    presentation = presentation_xml(semantic)
    expect(presentation).to include(
      '<span lang="fr">Commission Internationale</span>',
    )
    expect(presentation).to include(
      '<span lang="zh" script="Hant">漢字</span>',
    )
  end

  it "keeps inline markup inside a lang span" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A lang:fr[_What_] end.
    ADOC

    expect(semantic_xml(root)).to include(
      '<span lang="fr"><em>What</em></span>',
    )
  end

  it "drops the whitespace between adjacent lang macros" do
    root = build_source(<<~ADOC)
      = Example

      == Clause

      A lang:en[Hello] lang:fr[Bonjour] B.
    ADOC

    expect(semantic_xml(root)).to include(
      '<span lang="en">Hello</span><span lang="fr">Bonjour</span>',
    )
  end

  it "recovers a lang macro in a definition list item" do
    root = build_source(<<~ADOC)
      = Example

      == Abbreviated terms

      [glossary]
      CIE:: lang:fr[Commission Internationale de l'Eclairage] (International Commission on Illumination)
    ADOC
    semantic = semantic_xml(root)
    span_text = "(International Commission on Illumination)"

    expect(semantic).to include(
      "<span lang=\"fr\">Commission Internationale de l’Eclairage</span> " \
      "#{span_text}",
    )

    presentation = presentation_xml(semantic)
    expect(presentation).to include(
      "<span lang=\"fr\">Commission Internationale de l’Eclairage</span> " \
      "#{span_text}",
    )
  end
end
