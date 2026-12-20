# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Collection::Graph do
  let(:collection) { Metanorma::Document::Collection }
  let(:graph) { collection_section_graph }

  def diagnostic_codes(graph)
    graph.validate.diagnostics.map(&:code)
  end

  def find_diagnostic(graph, code)
    graph.validate.diagnostics.find { |diagnostic| diagnostic.code == code }
  end

  describe "identity lookup and structural navigation" do
    it "resolves local ids, canonical identities and aliases" do
      expect(graph.resolve("clause-1").title).to eq("Purpose")
      expect(graph.resolve("urn:demo:clause-1").title).to eq("Purpose")
      expect(graph.resolve("clause-cited").id).to eq("clause-3")
      expect(graph.find_node("missing")).to be_nil
      expect(graph.resolve_all("clause-1").map(&:id)).to eq(["clause-1"])
    end

    it "resolves variants of the same identity" do
      variants = collection_variant_graph
      expect(variants.resolve("urn:demo:term:1")).to be_nil
      expect(variants.resolve("urn:demo:term:1",
                              variant: { locale: "fr" }).id).to eq("term-fr")
      expect(variants.nodes_with_identity("urn:demo:term:1").map(&:id))
        .to eq(%w[term-en term-fr term-es])
      expect(variants.validate).to be_valid
    end

    it "navigates structural parent, children, ancestors and levels" do
      clause = graph.resolve("clause-1")
      expect(graph.structural_parent(clause).id).to eq("section-1")
      expect(graph.structural_children(graph.resolve("pub")).map(&:id))
        .to eq(["ed"])
      expect(graph.structural_children(graph.resolve("section-1")).map(&:id))
        .to eq(%w[clause-1 clause-2 figure-1])
      expect(graph.ancestors_of(clause).map(&:id))
        .to eq(%w[pub ed part-a section-1])
      expect(graph.structural_root(clause).id).to eq("pub")
      expect(graph.level_of(clause)).to eq(4)
      expect(graph.numbering_for(clause)).to eq("1.1.1.1")
      expect(graph.address_for(clause)).to eq("urn:demo:pub#clause-1")
      expect(graph.anchor_for(clause)).to eq("clause-1")
    end

    it "adds nodes and relations through the API" do
      target = described_class.new
      extra = collection_node("extra", "note", "Extra note")
      relation = collection_relation("contains", "pub", "extra", order: 1)
      expect(target.add_node(extra)).to be(target)
      expect(target.add_relation(relation)).to be(target)
      expect(target.nodes.map(&:id)).to eq(["extra"])
      expect(target.relations.map(&:to)).to eq(["extra"])
    end
  end

  describe "validation diagnostics" do
    it "accepts a structurally valid graph" do
      result = graph.validate
      expect(result).to be_valid
      expect(result.diagnostics).to be_empty
    end

    it "reports duplicate identities for the same identity and variant" do
      first = collection_node("a", "clause", "A", canonical: "urn:shared",
                                                  content_hash: "sha256:a")
      second = collection_node("b", "clause", "B", canonical: "urn:shared",
                                                   content_hash: "sha256:b")
      invalid = described_class.new(nodes: [first, second])
      diagnostic = find_diagnostic(invalid, "duplicate_identity")

      expect(diagnostic).not_to be_nil
      expect(diagnostic.details["node_ids"]).to eq(%w[a b])
      expect(diagnostic_codes(invalid)).to include("duplicate_identity")
    end

    it "does not treat different variants as duplicate identities" do
      expect(collection_variant_graph.validate).to be_valid
    end

    it "reports unresolved relation endpoints" do
      invalid = described_class.new(
        nodes: [collection_node("a", "clause", "A")],
        relations: [
          collection_relation("xref", "a", "missing"),
          collection_relation("xref", "nowhere", "a"),
        ],
      )
      diagnostics = invalid.validate.diagnostics.select do |diagnostic|
        diagnostic.code == "unresolved_relation_target"
      end

      expect(diagnostics.length).to eq(2)
      expect(diagnostics.map { |d| d.details["reference"] })
        .to contain_exactly("missing", "nowhere")
      expect(diagnostics.map { |d| d.details["endpoint"] })
        .to contain_exactly("to", "from")
    end

    it "reports structural cycles without hanging traversal" do
      nodes = %w[a b c].map do |id|
        collection_node(id, "section", id.upcase)
      end
      invalid = described_class.new(
        nodes: nodes,
        relations: [
          collection_relation("contains", "a", "b", order: 1),
          collection_relation("contains", "b", "c", order: 1),
          collection_relation("contains", "c", "a", order: 1),
        ],
      )
      diagnostic = find_diagnostic(invalid, "structural_cycle")

      expect(diagnostic).not_to be_nil
      expect(diagnostic.details["cycle"].length).to eq(4)
      expect(diagnostic.details["cycle"].first)
        .to eq(diagnostic.details["cycle"].last)
      expect { invalid.level_of(nodes.first) }.not_to raise_error
    end

    it "reports a self-referencing structural relation as a cycle" do
      invalid = described_class.new(
        nodes: [collection_node("a", "section", "A")],
        relations: [collection_relation("contains", "a", "a")],
      )
      expect(diagnostic_codes(invalid)).to include("structural_cycle")
    end

    it "reports conflicting aliases across identities" do
      first = collection_node("a", "clause", "A", canonical: "urn:a",
                                                  aliases: ["shared"])
      second = collection_node("b", "clause", "B", canonical: "urn:b",
                                                   aliases: ["shared"])
      invalid = described_class.new(nodes: [first, second])
      diagnostic = find_diagnostic(invalid, "conflicting_alias")

      expect(diagnostic).not_to be_nil
      expect(diagnostic.details["alias"]).to eq("shared")
      expect(diagnostic.details["canonicals"]).to eq(%w[urn:a urn:b])
    end

    it "reports an alias that collides with another node's canonical identity" do
      first = collection_node("a", "clause", "A", canonical: "urn:a",
                                                  aliases: ["urn:b"])
      second = collection_node("b", "clause", "B", canonical: "urn:b")
      invalid = described_class.new(nodes: [first, second])

      expect(diagnostic_codes(invalid)).to include("conflicting_alias")
    end

    it "does not report aliases shared by variants of the same identity" do
      first = collection_node("a-en", "term", "A", canonical: "urn:a",
                                                   aliases: ["a"],
                                                   variant: collection_variant(locale: "en"))
      second = collection_node("a-fr", "term", "A fr", canonical: "urn:a",
                                                       aliases: ["a"],
                                                       variant: collection_variant(locale: "fr"))
      valid = described_class.new(nodes: [first, second])
      expect(valid.validate).to be_valid
    end
  end

  describe "identity-keyed merge" do
    def identity_node(id, canonical:, content_hash:, aliases: [],
                      variant: nil, bindings: [], metadata: {})
      collection_node(
        id, "clause", "Title #{id}", canonical: canonical,
                                     aliases: aliases, content_hash: content_hash, variant: variant,
                                     metadata: metadata,
                                     source_bindings: bindings.map do |path|
                                       collection::SourceBinding.new(adapter: "manifest", path: path)
                                     end
      )
    end

    let(:collection) { Metanorma::Document::Collection }

    it "merges identical content with combined provenance, aliases and metadata" do
      left = described_class.new(
        nodes: [
          identity_node("left", canonical: "urn:shared",
                                content_hash: "sha256:same",
                                aliases: ["alias-left"],
                                bindings: ["left.adoc"],
                                metadata: { "owner" => "left", "shared" => "left" }),
          collection_node("target", "section", "Target"),
        ],
        relations: [collection_relation("contains", "target", "left", order: 1)],
      )
      right = described_class.new(
        nodes: [
          identity_node("right", canonical: "urn:shared",
                                 content_hash: "sha256:same",
                                 aliases: ["alias-right"],
                                 bindings: ["right.adoc"],
                                 metadata: { "added" => "right", "shared" => "right" }),
        ],
      )

      result = left.merge(right)
      expect(result.diagnostics).to be_empty
      expect(result).to be_valid

      merged = result.graph
      expect(merged.nodes.length).to eq(2)
      node = merged.resolve("urn:shared")
      expect(node.aliases).to contain_exactly("alias-left", "alias-right")
      expect(node.source_bindings.map(&:path))
        .to contain_exactly("left.adoc", "right.adoc")
      expect(node.metadata["owner"]).to eq("left")
      expect(node.metadata["added"]).to eq("right")
      expect(node.metadata["shared"]).to eq("left")
      expect(merged.resolve("alias-right").id).to eq("left")
    end

    it "merges aliases used as the canonical identity in the other graph" do
      left = described_class.new(
        nodes: [
          identity_node("left", canonical: "urn:canonical",
                                content_hash: "sha256:same",
                                aliases: ["urn:alias"]),
        ],
      )
      right = described_class.new(
        nodes: [
          identity_node("right", canonical: "urn:alias",
                                 content_hash: "sha256:same"),
        ],
      )

      result = left.merge(right)
      expect(result.diagnostics).to be_empty
      expect(result.graph.nodes.length).to eq(1)
      merged_node = result.graph.resolve("urn:alias")
      expect(merged_node.canonical_id).to eq("urn:canonical")
      expect(merged_node.aliases).to include("urn:alias")
    end

    it "keeps nodes with distinct variants as separate variants" do
      english = identity_node("en", canonical: "urn:shared",
                                    content_hash: "sha256:en",
                                    variant: collection_variant(locale: "en"))
      french = identity_node("fr", canonical: "urn:shared",
                                   content_hash: "sha256:fr",
                                   variant: collection_variant(locale: "fr"))

      result = described_class.new(nodes: [english]).merge(
        described_class.new(nodes: [french]),
      )
      expect(result.diagnostics).to be_empty
      expect(result.graph.nodes.map(&:id)).to eq(%w[en fr])
      expect(result.graph.validate).to be_valid
    end

    it "reports conflicting content as a diagnostic and keeps provenance" do
      left_binding = collection::SourceBinding.new(adapter: "manifest",
                                                   path: "left.adoc")
      right_binding = collection::SourceBinding.new(adapter: "manifest",
                                                    path: "right.adoc")
      left = described_class.new(
        nodes: [identity_node("left", canonical: "urn:shared",
                                      content_hash: "sha256:left",
                                      bindings: ["left.adoc"])],
      )
      right = described_class.new(
        nodes: [identity_node("right", canonical: "urn:shared",
                                       content_hash: "sha256:right",
                                       bindings: ["right.adoc"])],
      )

      result = left.merge(right)
      expect(result).not_to be_valid
      conflict = result.diagnostics.find do |diagnostic|
        diagnostic.code == "conflicting_content"
      end
      expect(conflict).not_to be_nil
      expect(conflict.details["content_hashes"])
        .to eq(%w[sha256:left sha256:right])
      expect(conflict.details["source_bindings"].map { |b| b["path"] })
        .to contain_exactly("left.adoc", "right.adoc")
      expect(result.graph.nodes.length).to eq(1)
      merged_node = result.graph.resolve("urn:shared")
      expect(merged_node.content_hash).to eq("sha256:left")
      expect(merged_node.source_bindings.map(&:path))
        .to contain_exactly("left.adoc", "right.adoc")
      expect(left_binding.same_binding?(left_binding)).to be(true)
      expect(right_binding.same_binding?(left_binding)).to be(false)
    end

    it "deduplicates identical relations while merging graphs" do
      nodes = [
        collection_node("a", "section", "A", canonical: "urn:a"),
        collection_node("b", "section", "B", canonical: "urn:b"),
      ]
      left = described_class.new(
        nodes: nodes,
        relations: [
          collection_relation("xref", "a", "b"),
          collection_relation("contains", "a", "b", order: 1),
        ],
      )
      right = described_class.new(
        nodes: nodes,
        relations: [
          collection_relation("xref", "a", "b"),
          collection_relation("cite", "a", "b"),
        ],
      )

      result = left.merge(right)
      expect(result.diagnostics).to be_empty
      expect(result.graph.relations.map(&:type))
        .to eq(%w[xref contains cite])
      expect(result.graph.nodes.map(&:id)).to eq(%w[a b])
    end

    it "merges in place with merge!" do
      left = described_class.new(
        nodes: [identity_node("left", canonical: "urn:shared",
                                      content_hash: "sha256:same")],
      )
      right = described_class.new(
        nodes: [identity_node("right", canonical: "urn:shared",
                                       content_hash: "sha256:same")],
      )
      expect(left.merge!(right)).to be(left)
      expect(left.nodes.length).to eq(1)
    end
  end

  describe "serialization round-trip" do
    it "preserves nodes, relations, metadata and identity through YAML and JSON" do
      graph.metadata["collection"] = "demo"
      yaml_copy = described_class.from_yaml(graph.to_yaml)
      json_copy = described_class.from_json(graph.to_json)

      [yaml_copy, json_copy].each do |copy|
        expect(copy.nodes.map(&:id)).to eq(graph.nodes.map(&:id))
        expect(copy.relations.map(&:type)).to eq(graph.relations.map(&:type))
        expect(copy.relations.map(&:order)).to eq(graph.relations.map(&:order))
        expect(copy.resolve("clause-1").identity.canonical)
          .to eq("urn:demo:clause-1")
        expect(copy.resolve("clause-cited").id).to eq("clause-3")
        expect(copy.validate).to be_valid
        expect(copy.metadata["collection"]).to eq("demo")
      end
    end
  end
end
