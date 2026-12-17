# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Document::Collection::ManifestAdapter do
  let(:collection) { Metanorma::Document::Collection }
  let(:fixture_dir) { collection_adapter_fixture_dir }

  describe "the manifest fixture path" do
    subject(:result) do
      described_class.new(root: fixture_dir).materialize
    end

    it "materializes nodes with provenance, payload and metadata" do
      expect([result.adapter, result.root]).to eq(["manifest", fixture_dir])
      expect(result).to be_valid
      expect(result.diagnostics).to be_empty
      graph = result.graph
      expect(graph.nodes.map { |node| [node.id, node.kind] }).to eq([
                                                                      ["s4-demo", "publication"],
                                                                      ["s4-part-1", "section"],
                                                                      ["s4-part-2", "section"],
                                                                      ["s4-part-3", "clause"],
                                                                    ])
      expect(graph.validate).to be_valid

      publication = graph.resolve("s4-demo")
      expect([publication.title, publication.kind,
              publication.variant.edition])
        .to eq(["S-4 Demo Collection", "publication", "4.10.0"])
      part = graph.resolve("s4-part-1")
      expect([part.title, part.identity.canonical, part.identity.aliases,
              part.identity.content_hash]).to eq([
                                                   "Part 1",
                                                   "urn:ihO:std:ihO:S-4:ed4.10.0:part-1",
                                                   ["s4-1"],
                                                   "sha256:part-1",
                                                 ])
      expect([part.variant.edition, part.variant.locale])
        .to eq(["4.10.0", "en"])
      binding = part.source_bindings.first
      expect([binding.adapter, binding.root, binding.path])
        .to eq(["manifest", fixture_dir, "documents/s4-part-1.adoc"])
      expect([part.payload.family, part.payload.ref, part.metadata["part"]])
        .to eq(["metanorma-document", "documents/s4-part-1.adoc", "A"])
    end

    it "materializes ordered containment and resolves aliases" do
      graph = result.graph
      publication = graph.resolve("s4-demo")
      expect(graph.relations.map do |relation|
        [relation.from, relation.to, relation.order]
      end).to eq([
                   ["s4-demo", "s4-part-1", 1],
                   ["s4-demo", "s4-part-2", 2],
                   ["s4-part-1", "s4-part-3", 1],
                 ])
      expect(graph.structural_children(publication).map(&:id))
        .to eq(%w[s4-part-1 s4-part-2])
      expect(graph.structural_parent(graph.resolve("s4-part-3")).id)
        .to eq("s4-part-1")
      expect(graph.resolve("s4-1").id).to eq("s4-part-1")
    end

    it "serializes the source result through lutaml-model mappings" do
      parsed = collection::SourceResult.from_yaml(result.to_yaml)

      expect(parsed.adapter).to eq("manifest")
      expect(parsed.graph.nodes.map(&:id)).to eq(result.graph.nodes.map(&:id))
      expect(parsed.graph.resolve("s4-part-3").title).to eq("Part 3")
      expect(parsed).to be_valid
    end
  end

  describe "adapter errors and interface" do
    it "reports a structured diagnostic when the manifest is missing" do
      Dir.mktmpdir do |dir|
        result = described_class.new(root: dir).materialize
        expect(result.adapter).to eq("manifest")
        expect(result).not_to be_valid
        expect(result.graph.nodes).to be_empty
        diagnostic = result.diagnostics.first
        expect(diagnostic.code).to eq("adapter_error")
        expect(diagnostic.subject).to include("manifest.yml")
      end
    end

    it "exposes the adapter registry and base interface" do
      expect(collection::SourceAdapter.names).to include("manifest")
      expect(collection::SourceAdapter.for("manifest"))
        .to be(collection::ManifestAdapter)
      expect(collection::SourceAdapter.for("unknown")).to be_nil

      base = collection::SourceAdapter.new(root: fixture_dir)
      expect(base.adapter_name).to be_nil
      expect { base.materialize }.to raise_error(NotImplementedError)
      expect(described_class.adapter_name).to eq("manifest")
    end
  end
end
