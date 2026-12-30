# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder extension metadata" do
  def build_source(source)
    document = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    Metanorma::Document::Builder.build(document, node: node)
  end

  it "emits the presentation metadata the document attributes declare" do
    root = build_source(<<~ADOC)
      = Example
      :presentation-metadata-color-secondary: #ca9831
      :presentation-metadata-backcover-text: iala.int
      :presentation-metadata-ul-label-list: &#x2022;, &#x2022;, &#x25cb;

      == Clause

      Text.
    ADOC

    presentation = root.metanorma_extension.presentation_metadata
    expect(presentation.color_secondary).to eq("#ca9831")
    expect(presentation.backcover_text).to eq("iala.int")
    expect(presentation.ul_label_list).to eq(["\u2022", "\u2022", "\u25cb"])
    expect(root.to_xml).to include(
      "<presentation-metadata>",
      "<color-secondary>#ca9831</color-secondary>",
      "<ul-label-list>\u2022</ul-label-list>",
    )
  end

  it "emits the semantic metadata the document attributes declare" do
    root = build_source(<<~ADOC)
      = Example
      :semantic-metadata-project-leader-firstname: Max
      :semantic-metadata-project-leader-lastname: Ungerer
      :semantic-metadata-upi: 000000000030257645

      == Clause

      Text.
    ADOC

    semantic = root.metanorma_extension.semantic_metadata
    expect(semantic.stage_published).to eq("false")
    expect(semantic.project_leader_firstname).to eq("Max")
    expect(semantic.project_leader_lastname).to eq("Ungerer")
    expect(semantic.upi).to eq("000000000030257645")
  end

  it "marks index terms case-sensitive when the document asks" do
    root = build_source(<<~ADOC)
      = Example
      :index-case-sensitive: true

      == Clause

      Text.
    ADOC

    expect(root.metanorma_extension.presentation_metadata.index_case_sensitive)
      .to eq("true")
  end
end
