# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleDescribes
require_relative "../../../support/site_pipeline_spec_helper"
require "fileutils"
require "tmpdir"

module CrossDocumentReferenceSpecModels
  class DocIdentifier < Lutaml::Model::Serializable
    attribute :id, :string
  end

  class BibItem < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :docidentifier, DocIdentifier, collection: true
    attribute :title, :string, collection: true
  end

  class Root < Lutaml::Model::Serializable
    attribute :bibdata, BibItem
    attribute :references, BibItem, collection: true
  end
end

RSpec.describe "cross-document reference resolution" do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model) { Metanorma::Document::SiteModel }

  def doc_identifier(text)
    CrossDocumentReferenceSpecModels::DocIdentifier.new(id: text)
  end

  def bib_item(id:, docidentifiers: [], titles: [])
    CrossDocumentReferenceSpecModels::BibItem.new(
      id: id,
      anchor: id,
      docidentifier: docidentifiers.map { |text| doc_identifier(text) },
      title: titles,
    )
  end

  def root(bibdata:, references: [])
    CrossDocumentReferenceSpecModels::Root.new(
      bibdata: bibdata,
      references: references,
    )
  end

  def entry(id, route, node_type: "document")
    site_model::ViewEntry.new(
      id: id, route: route, node_type: node_type,
      title: id, canonical_identity: "urn:test:#{id}",
      payload: collection::PayloadReference.new(
        family: "metanorma-document", ref: id,
      )
    )
  end

  def resolution(document, doc_key)
    site_model::PayloadCatalog::Resolution.new(
      model: document, document: document,
      content: nil, source_ref: doc_key, doc_key: doc_key,
      family: "metanorma-document"
    )
  end

  def build_index(aliases: {})
    spine = root(
      bibdata: bib_item(
        id: "spine-bibdata",
        docidentifiers: ["PDF-REF"],
        titles: ["PDF Reference"],
      ),
      references: [
        bib_item(
          id: "pdfa_appnote2_af",
          titles: ["PDF 2.0 Application Note 002: Associated Files"],
        ),
      ],
    )
    member = root(
      bibdata: bib_item(
        id: "member-bibdata",
        docidentifiers: ["AN-002 v2018-10-27 ed. 1"],
        titles: ["PDF 2.0 Application Note 002", "Associated Files"],
      ),
      references: [
        bib_item(
          id: "ISO_32000_2",
          docidentifiers: ["ISO 32000-2:2020"],
          titles: ["Document management — Portable document format"],
        ),
      ],
    )
    entries = [entry("spine", "/spine.html"), entry("member", "/member.html")]
    resolutions = {
      "spine" => resolution(spine, "spine"),
      "member" => resolution(member, "member"),
    }
    site_model::ContentIndex.new(entries, resolutions, aliases: aliases)
  end

  it "resolves bibliography entries to the cited document's route" do
    index = build_index(aliases: { "spine" => ["ISO 32000-2"] })

    expect(index.targets["pdfa_appnote2_af"]).to eq("/member.html")
    expect(index.targets["ISO_32000_2"]).to eq("/spine.html")
  end

  it "does not link a citation to the same document" do
    index = build_index

    expect(index.targets["ISO_32000_2"])
      .to eq("/member.html#ISO_32000_2")
    expect(index.targets["pdfa_appnote2_af"]).to eq("/member.html")
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleDescribes

RSpec.describe "collection pipeline source roots and source compilation" do
  let(:collection) { Metanorma::Document::Collection }

  def write_file(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  def demo_config
    collection::RenderingConfiguration.new(
      sources: [
        collection::SourceConfig.new(
          name: "demo",
          adapter: "manifest",
          url: "https://example.org/demo.git",
          ref: "main",
          options: { "manifest" => "metanorma.yml" },
        ),
      ],
      collection: "demo",
      edition: "current",
    )
  end

  it "materializes sources from source root overrides" do
    Dir.mktmpdir("source-roots") do |dir|
      write_file(File.join(dir, "metanorma.yml"), <<~YAML)
        metanorma:
          source:
            files:
              - sources/doc-a/document.adoc
          collection:
            name: Demo
            organization: PDF Association
      YAML
      write_file(File.join(dir, "sources/doc-a/document.adoc"), <<~ADOC)
        = Document A
        :title-main-en: Document A
      ADOC

      graph, diagnostics = collection::Pipeline.materialize_graph(
        demo_config, dir, config_root: dir,
                          source_roots: { "demo" => dir }
      )
      expect(diagnostics).to be_empty
      expect(graph.resolve("document-doc-a").title).to eq("Document A")
      expect(graph.metadata["collection"]).to eq("demo")
    end
  end

  it "reports a missing source root instead of reading the config root" do
    Dir.mktmpdir("source-roots-missing") do |dir|
      _graph, diagnostics = collection::Pipeline.materialize_graph(
        demo_config, dir, config_root: dir
      )
      expect(diagnostics.map(&:code)).to include("source_root_missing")
    end
  end

  it "reuses compiled presentation XML and parses its model" do
    Dir.mktmpdir("source-compiler") do |dir|
      source_root = File.join(dir, "source")
      doc_path = "sources/doc-a/document.adoc"
      write_file(File.join(source_root, doc_path), "= Doc\n")
      compile_dir = File.join(dir, "compiled")
      doc_dir = File.join(compile_dir, "document-doc-a")
      FileUtils.mkdir_p(doc_dir)
      fixture = File.expand_path("../../../fixtures/site/lantern-atlas.presentation.xml", __dir__)
      FileUtils.cp(fixture, File.join(doc_dir, "document.presentation.xml"))
      graph = collection::Graph.new(
        nodes: [
          collection::InformationNode.new(
            id: "document-doc-a",
            kind: "document",
            title: "Doc",
            identity: collection::Identity.new(canonical: "urn:test:doc"),
            source_bindings: [
              collection::SourceBinding.new(
                adapter: "manifest", root: source_root, path: doc_path,
              ),
            ],
            payload: collection::PayloadReference.new(
              family: "metanorma-document", ref: doc_path,
            ),
          ),
        ],
      )
      result = collection::SourceCompiler.new(
        graph: graph, compile_dir: compile_dir, cache: true,
      ).compile
      expect(result).to be_valid
      expect(result.payloads.keys).to eq([doc_path])
      expect(result.payload_roots[doc_path]).to eq(doc_dir)
      expect(result.compiled.first["presentation_xml"])
        .to eq(File.join(doc_dir, "document.presentation.xml"))
    end
  end

  it "reports a missing source file for compilation" do
    Dir.mktmpdir("source-compiler-missing") do |dir|
      graph = collection::Graph.new(
        nodes: [
          collection::InformationNode.new(
            id: "document-missing",
            kind: "document",
            title: "Missing",
            source_bindings: [
              collection::SourceBinding.new(
                adapter: "manifest",
                root: dir,
                path: "sources/missing/document.adoc",
              ),
            ],
          ),
        ],
      )
      result = collection::SourceCompiler.new(
        graph: graph, compile_dir: File.join(dir, "compiled"),
      ).compile
      expect(result).not_to be_valid
      expect(result.error_codes).to include("source_file_missing")
    end
  end
end
