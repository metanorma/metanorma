# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_pipeline_spec_helper"

RSpec.describe Metanorma::Document::Collection::GraphScope do
  let(:collection) { Metanorma::Document::Collection }

  def scope_for(graph, collection_name, edition = "12")
    described_class.new(
      graph, collection: collection_name, edition: edition
    )
  end

  def multi_collection_graph
    nodes = [
      scoped_node("publication:smol", "publication", "SMOL Collection",
                  collections: ["smol"]),
      scoped_node("edition:smol:12", "edition", "SMOL Edition 12",
                  collections: ["smol"], edition: "12"),
      scoped_node("edition:smol:11", "edition", "SMOL Edition 11",
                  collections: ["smol"], edition: "11"),
      scoped_node("publication:srl", "publication", "SRL Collection",
                  collections: ["srl"]),
      scoped_node("edition:srl:12", "edition", "SRL Edition 12",
                  collections: ["srl"], edition: "12"),
      scoped_node("document:smol-1", "document", "SMOL Document 1",
                  collections: ["smol"]),
      scoped_node("document:smol-2", "document", "SMOL Document 2",
                  collections: ["smol"]),
      scoped_node("document:shared", "document", "Shared Document",
                  collections: %w[smol srl]),
      scoped_node("document:srl-1", "document", "SRL Document 1",
                  collections: ["srl"]),
      scoped_node("section:smol-1-1", "section", "SMOL Section 1.1",
                  collections: ["smol"]),
      scoped_node("section:smol-1-2", "section", "SMOL Section 1.2",
                  collections: ["smol"]),
      scoped_node("section:shared", "section", "Shared Section",
                  collections: %w[smol srl]),
      scoped_node("section:srl-1", "section", "SRL Section 1",
                  collections: ["srl"]),
      scoped_node("schema:smol-s1", "schema", "SMOL Schema 1",
                  collections: ["smol"]),
      scoped_node("schema:smol-s2", "schema", "SMOL Schema 2",
                  collections: ["smol"]),
      scoped_node("schema:srl-s1", "schema", "SRL Schema 1",
                  collections: ["srl"]),
      scoped_node("concept:smol-s1-e1", "concept", "SMOL Entity 1",
                  collections: ["smol"], concept_type: "entity"),
      scoped_node("concept:srl-s1-e1", "concept", "SRL Entity 1",
                  collections: ["srl"], concept_type: "entity"),
    ]
    relations = [
      collection_relation("contains", "publication:smol", "edition:smol:12",
                          order: 1, role: "edition"),
      collection_relation("contains", "publication:smol", "edition:smol:11",
                          order: 2, role: "edition"),
      collection_relation("contains", "publication:srl", "edition:srl:12",
                          order: 1, role: "edition"),
      collection_relation("spine", "edition:smol:12", "document:smol-1",
                          order: 1, role: "member"),
      collection_relation("spine", "edition:smol:12", "document:smol-2",
                          order: 2, role: "member"),
      collection_relation("spine", "edition:smol:12", "document:shared",
                          order: 3, role: "member"),
      collection_relation("spine", "edition:srl:12", "document:srl-1",
                          order: 1, role: "member"),
      collection_relation("contains", "document:smol-1", "section:smol-1-1",
                          order: 1, role: "section"),
      collection_relation("contains", "document:smol-1", "section:smol-1-2",
                          order: 2, role: "section"),
      collection_relation("contains", "document:shared", "section:shared",
                          order: 1, role: "section"),
      collection_relation("contains", "document:srl-1", "section:srl-1",
                          order: 1, role: "section"),
      collection_relation("contains", "document:smol-1", "schema:smol-s1",
                          order: 1, role: "schema"),
      collection_relation("contains", "document:shared", "schema:smol-s2",
                          order: 1, role: "schema"),
      collection_relation("contains", "document:shared", "schema:srl-s1",
                          order: 2, role: "schema"),
      collection_relation("contains", "document:srl-1", "schema:srl-s1",
                          order: 1, role: "schema"),
      collection_relation("references-schema-entity", "document:smol-1",
                          "schema:smol-s1", role: "schema"),
      collection_relation("references-schema-entity", "document:smol-1",
                          "schema:srl-s1", role: "schema"),
      collection_relation("xref", "document:smol-1", "document:srl-1"),
      collection_relation("contains", "schema:smol-s1", "concept:smol-s1-e1",
                          order: 1, role: "concept"),
      collection_relation("contains", "schema:srl-s1", "concept:srl-s1-e1",
                          order: 1, role: "concept"),
      collection_relation("derived-from", "concept:smol-s1-e1", "schema:smol-s1",
                          role: "schema-entity"),
      collection_relation("derived-from", "concept:srl-s1-e1", "schema:srl-s1",
                          role: "schema-entity"),
      collection_relation("schema-reference", "schema:smol-s2", "schema:smol-s1",
                          role: "REFERENCE"),
    ]
    collection::Graph.new(
      schema_version: "1",
      metadata: { "collections" => [{ "name" => "smol" },
                                    { "name" => "srl" }] },
      nodes: nodes,
      relations: relations,
    )
  end

  def scoped_node(id, kind, title, collections:, **metadata)
    collection_node(
      id, kind, title,
      metadata: metadata.transform_keys(&:to_s)
        .merge("collections" => collections),
      payload: collection::PayloadReference.new(
        family: "metanorma-document", ref: "payload/#{id}",
      )
    )
  end

  describe "collection-scoped evaluation over a multi-collection graph" do
    let(:graph) { multi_collection_graph }
    let(:smol) { scope_for(graph, "smol", "12") }

    it "selects only nodes whose collection metadata includes the scope" do
      expect(smol).to be_active
      expect(smol.nodes.map(&:id)).to contain_exactly(
        "publication:smol", "edition:smol:12",
        "document:smol-1", "document:smol-2", "document:shared",
        "section:smol-1-1", "section:smol-1-2", "section:shared",
        "schema:smol-s1", "schema:smol-s2",
        "concept:smol-s1-e1"
      )
      expect(smol.nodes.map(&:id)).not_to include(
        "edition:smol:11", "document:srl-1", "section:srl-1",
        "schema:srl-s1", "concept:srl-s1-e1"
      )
      expect(smol.nodes_of_kind("document").map(&:id))
        .to contain_exactly("document:smol-1", "document:smol-2",
                            "document:shared")
      expect(smol.nodes_of_kind("edition").map(&:id)).to eq(["edition:smol:12"])
    end

    it "includes a node in every collection it declares" do
      srl = scope_for(graph, "srl", "12")
      expect(srl.nodes.map(&:id)).to include(
        "document:shared", "section:shared", "document:srl-1"
      )
      expect(srl.nodes.map(&:id)).not_to include("document:smol-1")
    end

    it "resolves identities and references only through in-scope nodes" do
      expect(smol.resolve("document:smol-1").title).to eq("SMOL Document 1")
      expect(smol.resolve("urn:demo:document:smol-1").id)
        .to eq("document:smol-1")
      expect(smol.resolve("document:srl-1")).to be_nil
      expect(smol.resolve("schema:srl-s1")).to be_nil
      expect(smol.resolve_all("document:srl-1")).to be_empty
      expect(smol.resolve_all("document:shared").map(&:id))
        .to eq(["document:shared"])
      expect(smol.node_by_id("document:srl-1")).to be_nil
      expect(smol.node_by_id("document:smol-1").id).to eq("document:smol-1")
      expect(smol.nodes_with_identity("urn:demo:document:shared").map(&:id))
        .to eq(["document:shared"])
    end

    it "keeps structural context inside the scope" do
      shared_section = smol.resolve("section:shared")
      expect(smol.structural_parent(shared_section).id)
        .to eq("document:shared")
      expect(smol.structural_children(smol.resolve("document:shared")).map(&:id))
        .to eq(["section:shared", "schema:smol-s2"])
      expect(smol.ancestors_of(shared_section).map(&:id)).to eq(
        %w[publication:smol edition:smol:12 document:shared],
      )
      expect(smol.level_of(shared_section)).to eq(3)
      expect(smol.structural_root(shared_section).id).to eq("publication:smol")
      expect(smol.numbering_for(shared_section)).to eq("1.3.1")
      expect(smol.address_for(shared_section)).to eq(
        "urn:demo:publication:smol#section:shared",
      )
      expect(smol.structural_roots.map(&:id)).to eq(["publication:smol"])
    end

    it "filters outgoing and incoming relation endpoints by scope" do
      doc = smol.resolve("document:smol-1")
      links = smol.outgoing_relations(doc).map do |relation|
        [relation.type, relation.to]
      end
      expect(links).to contain_exactly(
        ["contains", "section:smol-1-1"],
        ["contains", "section:smol-1-2"],
        ["contains", "schema:smol-s1"],
        ["references-schema-entity", "schema:smol-s1"],
      )
      shared_doc = smol.resolve("document:shared")
      expect(smol.outgoing_relations(shared_doc).map(&:to))
        .to eq(["section:shared", "schema:smol-s2"])
    end

    it "does not mutate the shared graph or its nodes" do
      before_nodes = graph.nodes.map do |node|
        [node.id, node.kind, node.title, JSON.generate(node.metadata),
         node.canonical_id, node.variant_key]
      end
      before_relations = graph.relations.map do |relation|
        [relation.type, relation.from, relation.to, relation.order,
         relation.role]
      end

      smol.nodes.each do |node|
        smol.structural_children(node)
        smol.outgoing_relations(node)
        smol.ancestors_of(node)
        smol.numbering_for(node)
        smol.address_for(node)
      end
      scope_for(graph, "srl", "12").nodes.map(&:id)

      expect(graph.nodes.map do |node|
        [node.id, node.kind, node.title, JSON.generate(node.metadata),
         node.canonical_id, node.variant_key]
      end).to eq(before_nodes)
      expect(graph.relations.map do |relation|
        [relation.type, relation.from, relation.to, relation.order,
         relation.role]
      end).to eq(before_relations)
      expect(graph.nodes.length).to eq(18)
    end

    it "evaluates views over the scope without leaking other collections" do
      view = collection::View.new(
        name: "smol-concepts",
        query: collection::NodeQuery.new(
          kind: "concept",
          metadata: { "concept_type" => "entity" },
        ),
      )
      scoped = view.entries(smol)
      expect(scoped.map { |entry| entry.node.id }).to eq(["concept:smol-s1-e1"])
      expect(view.validate(smol)).to be_valid

      unscoped = view.entries(graph)
      expect(unscoped.map { |entry| entry.node.id }).to contain_exactly(
        "concept:smol-s1-e1", "concept:srl-s1-e1"
      )
    end
  end

  describe "collection metadata shapes" do
    it "accepts metadata.collection strings and graph-level fallback" do
      nodes = [
        collection_node(
          "s4-en", "publication", "S-4 Publication",
          metadata: { "collection" => "s-4" }
        ),
        collection_node("s4-section", "section", "Scope"),
        collection_node("other", "section", "Other collection",
                        metadata: { "collection" => "other" }),
      ]
      graph = collection::Graph.new(
        metadata: { "collection" => "s-4" },
        nodes: nodes,
        relations: [
          collection_relation("contains", "s4-en", "s4-section", order: 1),
        ],
      )

      s4 = scope_for(graph, "s-4", nil)
      expect(s4).to be_active
      expect(s4.collection_metadata?(nodes[0])).to be(true)
      expect(s4.collection_metadata?(nodes[1])).to be(false)
      expect(s4.nodes.map(&:id)).to contain_exactly("s4-en", "s4-section")

      other = scope_for(graph, "other", nil)
      expect(other.nodes.map(&:id)).to eq(["other"])
    end

    it "lets node metadata.collections take precedence over graph fallback" do
      graph = collection::Graph.new(
        metadata: { "collection" => "s-4" },
        nodes: [
          collection_node(
            "member", "document", "Member",
            metadata: { "collections" => ["s-4"] }
          ),
          collection_node(
            "foreign", "document", "Foreign",
            metadata: { "collections" => ["other"] }
          ),
          collection_node("fallback", "document", "Fallback"),
        ],
      )
      scope = scope_for(graph, "s-4", nil)
      expect(scope.nodes.map(&:id)).to contain_exactly("member", "fallback")
    end

    it "leaves graphs without collection metadata unscoped" do
      graph = collection::Graph.new(
        nodes: [
          collection_node("a", "section", "A"),
          collection_node("b", "section", "B"),
        ],
      )
      scope = scope_for(graph, "smol", nil)
      expect(scope).not_to be_active
      expect(scope.nodes.map(&:id)).to eq(%w[a b])
    end
  end

  describe "graph validation memoization" do
    it "caches validation and invalidates it when nodes are added" do
      graph = collection::Graph.new(
        nodes: [collection_node("a", "section", "A"),
                collection_node("b", "section", "B")],
        relations: [collection_relation("contains", "a", "b", order: 1)],
      )
      first = graph.validate
      expect(graph.validate).to be(first)
      expect(first).to be_valid

      graph.add_node(collection_node("c", "section", "C"))
      graph.add_relation(collection_relation("contains", "b", "c", order: 1))
      expect(graph.validate).to be_valid
      expect(graph.validate).not_to be(first)
      expect(graph.validate.diagnostics.map(&:code)).to be_empty
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
