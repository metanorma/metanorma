# frozen_string_literal: true

require "spec_helper"
require "metanorma/document/site/graph"

RSpec.describe Metanorma::Document::Site::Graph do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:collection) do
    Metanorma::DocumentCollection::Root.from_xml(
      File.read(File.join(directory, "collection.xml")),
    )
  end
  let(:documents) do
    collection.entry.entry.to_h do |entry|
      [entry.target, Metanorma::Standoc::Document::Root.from_xml(
        File.read(File.join(directory, entry.fileref)),
      )]
    end
  end
  let(:graph) { described_class.new(collection, documents: documents) }

  def section(id, key = "lantern-frame", tree = graph)
    tree.nodes.find { |node| node.document_key == key && node.source_id == id }
  end

  it "builds every section in document order, including the id-less clause" do
    expect(graph.roots.map(&:document_key)).to eq(%w[lantern-frame lantern-signal])
    expect(graph.nodes.map(&:source_id)).to eq(
      ["foreword", "introduction", "scope", "assembly", "joints", "pins", nil,
       "annex-a", "packing", "bibliography", "foreword", "introduction",
       "scope", "timing", "pause", "annex-a", "bibliography"],
    )
    expect(graph.nodes.map(&:kind)).to include(:foreword, :introduction,
                                               :clause, :annex, :references)
  end

  it "skips the content hashes when asked not to hash content" do
    allow(Metanorma::Document::Site::ModelTree).to receive(:content_hash).and_call_original
    built = described_class.new(collection, documents: documents, hash_content: false)
    expect(Metanorma::Document::Site::ModelTree).not_to have_received(:content_hash)
    expect(built.nodes.map(&:content_hash)).to all(be_nil)
    expect(built.nodes.map(&:anchor)).to eq(graph.nodes.map(&:anchor))
  end

  it "exposes a unique anchor, hash, parent, children and links for every section" do
    anchors = (graph.roots + graph.nodes).map(&:anchor)
    expect(anchors.uniq).to eq(anchors)
    graph.nodes.each do |node|
      expect(node.anchor).to match(/\A[a-z0-9-]+\z/)
      expect(node.content_hash).to match(/\A[0-9a-f]{64}\z/)
      expect(node.parent.children).to include(node)
      expect(node.children).to be_an(Array)
      expect(node.outgoing_links).to be_an(Array)
    end
    expect(section("joints").children).to eq([section("pins")])
    expect(section("packing").parent).to eq(section("annex-a"))
    expect(section("scope").parent).to eq(graph.roots.first)
    expect(section("pins").children).to be_empty
  end

  it "keeps cross-document, figure, table and secondary xref targets" do
    expect(section("introduction").outgoing_links).to eq(["lantern-signal#scope"])
    expect(section("assembly").outgoing_links).to eq(
      ["frame-sketch", "frame-sizes", "lantern-signal#timing"],
    )
    expect(section("pins").outgoing_links).to eq(["lantern-signal#timing"])
    expect(section("joints").outgoing_links).to be_empty
    expect(section("scope", "lantern-signal").outgoing_links)
      .to eq(["lantern-frame#assembly"])
  end

  it "retains presentation titles, figures and tables in the section model" do
    assembly = section("assembly").model
    expect(Metanorma::Document::PlainText.call(assembly.fmt_title)).to eq("2 Frame assembly")
    expect(assembly.figures.map(&:id)).to eq(["frame-sketch"])
    expect(assembly.tables.map(&:id)).to eq(["frame-sizes"])
  end

  it "records external and citation targets once, including links inside tables" do
    scope = documents.fetch("lantern-frame").sections.clause.first
    scope.paragraphs = [Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(<<~XML)]
      <p><link target="https://example.test/notes">Notes</link>
      <eref bibitemid="workshop-notes">Workshop notes</eref>
      <link target="https://example.test/notes">Notes again</link></p>
    XML
    table = documents.fetch("lantern-frame").sections.clause.last.tables.first
    table.tbody.tr.first.td.last.xref = [
      Metanorma::Document::Components::Inline::XrefElement.new(target: "table-link"),
    ]
    expect(section("scope").outgoing_links).to eq(
      ["https://example.test/notes", "workshop-notes"],
    )
    expect(section("assembly").outgoing_links).to include("table-link")
  end

  it "rebuilds stable hashes and anchors from independently parsed documents" do
    reparsed = documents.transform_values do |document|
      # Re-read original XML, avoiding serialization as a hash input.
      entry = collection.entry.entry.find do |item|
        documents[item.target].equal?(document)
      end
      document.class.from_xml(File.read(File.join(directory, entry.fileref)))
    end
    rebuilt = described_class.new(collection, documents: reparsed)
    expect(rebuilt.nodes.map(&:content_hash)).to eq(graph.nodes.map(&:content_hash))
    expect(rebuilt.nodes.map(&:anchor)).to eq(graph.nodes.map(&:anchor))
  end

  it "changes hashes for edited table content and ancestors, not other sections" do
    original = graph
    table = section("assembly").model.tables.first
    table.tbody.tr.first.td.last.text = ["5"]
    rebuilt = described_class.new(collection, documents: documents)
    expect(section("assembly", "lantern-frame", rebuilt).content_hash)
      .not_to eq(section("assembly", "lantern-frame", original).content_hash)
    expect(rebuilt.roots.first.content_hash).not_to eq(original.roots.first.content_hash)
    expect(section("scope", "lantern-frame", rebuilt).content_hash)
      .to eq(section("scope", "lantern-frame", original).content_hash)
    expect(rebuilt.nodes.map(&:anchor)).to eq(original.nodes.map(&:anchor))
  end

  it "disambiguates repeated IDs within a document deterministically" do
    documents.fetch("lantern-frame").sections.clause.last.id = "scope"
    anchors = graph.nodes.map(&:anchor)
    expect(anchors.uniq).to eq(anchors)
    expect(described_class.new(collection, documents: documents).nodes.map(&:anchor))
      .to eq(anchors)
  end

  it "rejects missing document models rather than silently losing sections" do
    documents.delete("lantern-signal")
    expect { graph }.to raise_error(KeyError, /lantern-signal/)
  end

  it "rejects duplicate document keys" do
    collection.doc_container.last.id = "lantern-frame"
    expect { graph }.to raise_error(ArgumentError, /nonempty and unique/)
  end

  it "rejects blank document keys" do
    collection.doc_container.first.id = nil
    expect { graph }.to raise_error(ArgumentError, /nonempty and unique/)
  end

  it "accepts a flavor root that does not inherit from Document::Root" do
    xml = File.read(File.join(directory, "lantern-frame.presentation.xml"))
    iso = Metanorma::Iso::Document::Root.from_xml(xml)
    expect(iso).not_to be_a(Metanorma::Document::Root)
    graph = described_class.new(
      Metanorma::DocumentCollection::Root.new(
        doc_container: [Metanorma::DocumentCollection::DocContainer.new(id: "lantern-frame")],
      ),
      documents: { "lantern-frame" => iso },
    )
    expect(graph.nodes).not_to be_empty
  end
end
