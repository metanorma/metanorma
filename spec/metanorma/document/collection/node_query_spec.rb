# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Collection::NodeQuery do
  let(:collection) { Metanorma::Document::Collection }

  def node(id, kind)
    collection::InformationNode.new(
      id: id, kind: kind, title: id,
      identity: collection::Identity.new(canonical: "urn:demo:#{id}"),
    )
  end

  def contains(from, to, role)
    collection::Relation.new(
      type: "contains", from: from.id, to: to.id, order: 1, role: role,
    )
  end

  let(:part) { node("part-a-en", "part") }
  let(:top_clause) { node("part-a-clause-schema-en", "clause") }
  let(:nested_clause) { node("part-a-clause-entity-en", "clause") }
  let(:graph) do
    collection::Graph.new(
      nodes: [part, top_clause, nested_clause],
      relations: [
        contains(part, top_clause, "clause"),
        contains(top_clause, nested_clause, "subclause"),
      ],
    )
  end

  it "selects entries whose ancestors include a declared kind" do
    query = described_class.new(
      kind: "clause", ancestor_kinds: ["part"],
    )

    expect(query.select(graph).map { |entry| entry.node.id })
      .to contain_exactly("part-a-clause-schema-en",
                          "part-a-clause-entity-en")
  end

  it "narrows the clause grain to a depth" do
    query = described_class.new(
      kind: "clause", ancestor_kinds: ["part"], depth: 1,
    )

    expect(query.select(graph).map { |entry| entry.node.id })
      .to contain_exactly("part-a-clause-schema-en")
  end

  it "ignores the ancestor filter when it is empty" do
    query = described_class.new(kind: "clause")

    expect(query.select(graph).map { |entry| entry.node.id })
      .to contain_exactly("part-a-clause-schema-en",
                          "part-a-clause-entity-en")
  end

  it "round-trips ancestor_kinds through the configuration YAML mapping" do
    query = described_class.from_yaml(<<~YAML)
      kind: clause
      ancestor_kinds:
        - part
      depth: 3
    YAML

    expect(query.ancestor_kinds).to eq(["part"])
    expect(query.depth).to eq(3)
  end
end
