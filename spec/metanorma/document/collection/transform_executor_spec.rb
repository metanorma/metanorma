# frozen_string_literal: true

require_relative "../../../support/transform_spec_helper"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe Metanorma::Document::Collection::TransformExecutor do
  let(:collection) { Metanorma::Document::Collection }
  let(:definition_path) do
    File.expand_path("../../../../data/transforms/derive-schema-concepts.yaml",
                     __dir__)
  end
  let(:graph) do
    collection::Graph.new(
      nodes: [
        collection_node(
          "schema:action_schema", "schema", "action_schema",
          variant: collection_variant(edition: "8", language: "en"),
          metadata: { "schema_id" => "action_schema", "element_count" => 17 }
        ),
        collection_node(
          "schema:approval_schema", "schema", "approval_schema",
          variant: collection_variant(edition: "8", language: "en"),
          metadata: { "schema_id" => "approval_schema" }
        ),
        collection_node("document-41", "document", "ISO 10303-41"),
      ],
    )
  end
  let(:definition) do
    collection::TransformLoader.load_file(definition_path).definition
  end

  it "executes select + derive_nodes with typed expressions" do
    result = described_class.new(graph: graph, definition: definition).call

    expect(result).to be_valid
    expect(result.step_count).to eq(2)
    expect(result.nodes.map(&:id)).to eq(
      ["concept-summary:schema:action_schema",
       "concept-summary:schema:approval_schema"],
    )
    expect(result.nodes.map(&:kind)).to eq(%w[concept concept])
    expect(result.nodes.first.title).to eq("action_schema summary")
    expect(result.nodes.first.canonical_id).to eq(
      "urn:derived:concept-summary:schema:action_schema",
    )
    expect(result.nodes.first.metadata["schema_id"]).to eq("schema:action_schema")
    expect(result.nodes.first.metadata["generated_suffix"]).to eq("concept")
    expect(result.nodes.first.variant.language).to eq("en")

    relations = result.graph.relations.select { |r| r.type == "derived-from" }
    expect(relations.map(&:from)).to eq(result.nodes.map(&:id))
    expect(relations.map(&:to)).to eq(
      ["schema:action_schema", "schema:approval_schema"],
    )
    expect(result.graph.nodes.size).to eq(5)
    expect(graph.nodes.size).to eq(3)
  end

  it "binds parameter defaults and overrides into expressions" do
    result = described_class.new(
      graph: graph,
      definition: definition,
      parameters: { suffix: "custom" },
    ).call

    expect(result).to be_valid
    expect(result.nodes.first.metadata["generated_suffix"]).to eq("custom")
  end

  it "filters current nodes and adds relations through derive_relations" do
    transform = collection::TransformDefinition.new(
      id: "link-schemas",
      steps: [
        collection::TransformStep.new(
          type: "select",
          query: collection::NodeQuery.new(kind: "schema"),
        ),
        collection::TransformStep.new(
          type: "filter",
          condition: collection::TransformExpression.new(
            function: "equals",
            arguments: [
              collection::TransformExpression.new(path: "node.metadata.schema_id"),
              collection::TransformExpression.new(literal: "action_schema"),
            ],
          ),
        ),
        collection::TransformStep.new(
          type: "derive_relations",
          relation_type: "linked-to",
          relation_role: "see-also",
          target: collection::TransformExpression.new(path: "params.target"),
        ),
      ],
      parameters: [
        collection::TransformParameter.new(name: "target", required: true),
      ],
    )

    result = described_class.new(
      graph: graph,
      definition: transform,
      parameters: { target: "schema:approval_schema" },
    ).call

    expect(result).to be_valid
    expect(result.nodes.map(&:id)).to eq(["schema:action_schema"])
    relation = result.graph.relations.find { |r| r.type == "linked-to" }
    expect(relation.from).to eq("schema:action_schema")
    expect(relation.to).to eq("schema:approval_schema")
    expect(relation.role).to eq("see-also")
  end

  it "delegates arbitrary computation to registered typed operators" do
    operator = Class.new(collection::TransformOperator) do
      operator_name "append-node"
      operator_version "1"

      def call(graph:, nodes:, parameters:, options: {})
        suffix = options["suffix"] || parameters["suffix"]
        derived = nodes.map do |node|
          Metanorma::Document::Collection::InformationNode.new(
            id: "#{node.id}:#{suffix}",
            kind: "note",
            title: "#{node.title} note",
            identity: Metanorma::Document::Collection::Identity.new(
              canonical: "urn:derived:#{node.id}:#{suffix}",
            ),
          )
        end
        derived.each { |node| graph.add_node(node) }
        Metanorma::Document::Collection::TransformOperatorResult.new(
          graph: graph, nodes: derived,
        )
      end
    end
    registry = collection::TransformRegistry.new
    registry.register(operator)

    transform = collection::TransformDefinition.new(
      id: "operator-step",
      steps: [
        collection::TransformStep.new(
          type: "select",
          query: collection::NodeQuery.new(kind: "schema"),
        ),
        collection::TransformStep.new(
          type: "operator",
          operator: "append-node",
          operator_version: "1",
          options: { "suffix" => "note" },
        ),
      ],
    )

    result = described_class.new(
      graph: graph,
      definition: transform,
      registry: registry,
    ).call

    expect(result).to be_valid
    expect(result.nodes.map(&:kind)).to eq(%w[note note])
    expect(result.nodes.first.title).to eq("action_schema note")
    expect(result.graph.nodes.size).to eq(5)
  end

  it "reports unknown operators and unknown expression functions as diagnostics" do
    bad_operator = collection::TransformDefinition.new(
      id: "bad-operator",
      steps: [
        collection::TransformStep.new(
          type: "operator",
          operator: "does-not-exist",
        ),
      ],
    )
    result = described_class.new(graph: graph, definition: bad_operator).call
    expect(result.errors.map(&:code)).to include("unknown_transform_operator")

    bad_filter = collection::TransformDefinition.new(
      id: "bad-filter",
      steps: [
        collection::TransformStep.new(
          type: "filter",
          condition: collection::TransformExpression.new(
            function: "not-a-builtin",
            arguments: [
              collection::TransformExpression.new(literal: "x"),
            ],
          ),
        ),
      ],
    )
    filter_result = described_class.new(graph: graph, definition: bad_filter).call
    expect(filter_result.errors.map(&:code)).to include(
      "unknown_transform_function",
    )
  end
end
