# frozen_string_literal: true

require_relative "../../spec_helper"
require "ceradoc"
require "tmpdir"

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

  it "protects bare URLs in metadata when the source starts with a blank line" do
    Dir.mktmpdir("mxg-metadata-links") do |dir|
      path = File.join(dir, "document.adoc")
      File.write(path, "\n= Example\n" \
                       ":presentation-metadata-backcover-text: https://pdfa.org\n\n" \
                       "== Clause\n\nText.\n")
      document = Metanorma::Document::Builder::Source.parse(
        File.read(path), format: :asciidoc, base_dir: dir, docfile: path,
                        resolve_includes: false,
      )
      node = Metanorma::Document::Builder::Attributes.from_document(
        document, filename: path,
      )
      root = Metanorma::Document::Builder.build(document, node: node)

      expect(root.metanorma_extension.presentation_metadata.backcover_text)
        .to eq("link:++https://pdfa.org++[]")
    end
  end

  it "keeps metadata URLs unescaped when the source has no leading blank line" do
    Dir.mktmpdir("mxg-metadata-links") do |dir|
      path = File.join(dir, "document.adoc")
      File.write(path, "= Example\n" \
                       ":presentation-metadata-backcover-text: https://pdfa.org\n\n" \
                       "== Clause\n\nText.\n")
      document = Metanorma::Document::Builder::Source.parse(
        File.read(path), format: :asciidoc, base_dir: dir, docfile: path,
                        resolve_includes: false,
      )
      node = Metanorma::Document::Builder::Attributes.from_document(
        document, filename: path,
      )
      root = Metanorma::Document::Builder.build(document, node: node)

      expect(root.metanorma_extension.presentation_metadata.backcover_text)
        .to eq("https://pdfa.org")
    end
  end

  it "parses the alt text of a cover-page image document attribute" do
    root = build_source(<<~ADOC)
      = Example
      :coverpage-image: image:cover.png["Cover alt text"]

      == Clause

      Text.
    ADOC
    image = root.metanorma_extension.presentation_metadata
      .coverpage_image.image.first

    expect(image.src).to eq("cover.png")
    expect(image.alt).to eq("Cover alt text")
  end
end
