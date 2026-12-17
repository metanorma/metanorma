# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_pipeline_spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Document::Collection::Pipeline do
  let(:collection) { Metanorma::Document::Collection }
  let(:fixtures_root) do
    File.expand_path("../../../fixtures/collection/site_pipeline/transform",
                     __dir__)
  end
  let(:config_path) { File.join(fixtures_root, "config.yml") }
  let(:graph_path) do
    File.join(fixtures_root, "model", "collection-graph.yaml")
  end

  def loaded_config
    collection::ConfigurationLoader.load_file(config_path).configuration
  end

  def loaded_graph
    collection::GraphLoader.load_file(graph_path).graph
  end

  def pipeline_with_config(config, graph, config_root: fixtures_root)
    described_class.new(
      configuration: config,
      graph: graph,
      root: fixtures_root,
      config_root: config_root,
    )
  end

  def config_with_transform(name:, version:, file:, parameters: nil)
    config = loaded_config
    config.transforms = [
      collection::TransformReference.new(
        name: name, version: version, file: file, parameters: parameters,
      ),
    ]
    config
  end

  def expect_failure_before_write(config, graph, codes,
                                  config_root: fixtures_root)
    pipeline = pipeline_with_config(
      config, graph, config_root: config_root
    )
    expect(pipeline.validate).not_to be_valid

    summary = pipeline.plan(output: "site_spa")
    expect(summary).not_to be_valid
    expect(summary.error_codes).to include(*codes)
    expect(summary.transform_diagnostics.map(&:code)).to include(*codes)
    expect(summary.output("site_spa").transform_diagnostics.map(&:code))
      .to include(*codes)
    expect(summary.output("site_spa").error_codes).to include(*codes)
    payload = JSON.parse(summary.to_json)
    expect(payload["transform_diagnostics"].map { |item| item["code"] })
      .to include(*codes)

    Dir.mktmpdir("transform-failure") do |dir|
      result = pipeline.build(output: "site_spa", destination_root: dir)
      expect(result).not_to be_valid
      expect(result.error_codes).to include(*codes)
      expect(Dir.children(dir)).to be_empty
    end
  end

  it "executes declared transforms before planning and fills the summary" do
    pipeline = described_class.load(config_path: config_path)
    original_node_ids = pipeline.source_graph.nodes.map(&:id)
    original_relation_count = pipeline.source_graph.relations.length

    summary = pipeline.plan

    expect(summary).to be_valid
    expect(summary.error_codes).to be_empty
    expect(summary.transforms).to eq(["derive-schema-concepts"])
    expect(summary.transform_diagnostics).to be_empty

    concept = pipeline.effective_graph
      .resolve("concept-summary:schema:action_schema")
    expect(concept).not_to be_nil
    expect(concept.kind).to eq("concept")
    expect(concept.title).to eq("action_schema summary")
    expect(concept.metadata["schema_id"]).to eq("schema:action_schema")
    expect(concept.metadata["generated_suffix"]).to eq("concept")

    relation = pipeline.effective_graph.relations.find do |item|
      item.type == "derived-from" &&
        item.from == "concept-summary:schema:action_schema"
    end
    expect(relation.to).to eq("schema:action_schema")
    expect(pipeline.effective_graph.nodes.length).to eq(5)
    derived_ids = %w[concept-summary:schema:action_schema
                     concept-summary:schema:approval_schema]
    expect(pipeline.graph.nodes.map(&:id))
      .to eq(original_node_ids + derived_ids)
    expect(pipeline.source_graph.nodes.map(&:id)).to eq(original_node_ids)
    expect(pipeline.source_graph.relations.length)
      .to eq(original_relation_count)

    spa = summary.output("site_spa")
    expect(spa.status).to eq("planned")
    expect(spa.entry_count).to eq(5)
    expect(spa.transforms).to eq(["derive-schema-concepts"])
    expect(spa.routes).to include(
      "/document/document-iso-10303-41/index.html",
      "/schema/schema-action-schema/index.html",
      "/concept/concept-summary-schema-action-schema/index.html",
    )

    concepts = summary.output("concepts_static")
    expect(concepts.entry_count).to eq(2)
    expect(concepts.routes).to include(
      "/concept/concept-summary-schema-action-schema.html",
    )

    payload = JSON.parse(summary.to_json)
    expect(payload["transforms"]).to eq(["derive-schema-concepts"])
    expect(payload["transform_diagnostics"]).to eq([])
    expect(payload["outputs"].map { |item| item["transforms"] }.uniq)
      .to eq([["derive-schema-concepts"]])

    round_tripped = described_class::Summary.from_yaml(summary.to_yaml)
    expect(round_tripped.transforms).to eq(["derive-schema-concepts"])
    expect(round_tripped.outputs.first.transforms)
      .to eq(["derive-schema-concepts"])
  end

  it "builds outputs from the transformed graph with derived links" do
    pipeline = described_class.load(config_path: config_path)
    Dir.mktmpdir("transform-build") do |dir|
      result = pipeline.build(destination_root: dir)

      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      model = result.models["site_spa"]
      expect(model).to be_valid
      entry = model.entry("concept-summary:schema:action_schema")
      expect(entry).not_to be_nil
      link = entry.links.find { |item| item.type == "derived-from" }
      expect(link.target).to eq("schema:action_schema")
      expect(link.route).to eq("/schema/schema-action-schema/index.html")

      static = result.emit_result("site_static")
      expect(
        static.file("concept/concept-summary-schema-action-schema.html"),
      ).not_to be_nil

      payload = JSON.parse(result.summary.to_json)
      expect(payload["transforms"]).to eq(["derive-schema-concepts"])
      expect(payload["outputs"].map { |item| item["transforms"] }.uniq)
        .to eq([["derive-schema-concepts"]])
    end
    expect(pipeline.source_graph.nodes.length).to eq(3)
    expect(pipeline.source_graph.relations.length).to eq(2)
    expect(pipeline.graph.nodes.length).to eq(5)
  end

  it "applies reference parameters over transform defaults" do
    config = config_with_transform(
      name: "derive-schema-concepts",
      version: "1",
      file: "data/transforms/derive-schema-concepts.yaml",
      parameters: { "suffix" => "custom" },
    )
    pipeline = pipeline_with_config(config, loaded_graph)

    summary = pipeline.plan(output: "site_spa")

    expect(summary).to be_valid
    concept = pipeline.effective_graph
      .resolve("concept-summary:schema:action_schema")
    expect(concept.metadata["generated_suffix"]).to eq("custom")
  end

  it "resolves transform declarations relative to the actual config path" do
    Dir.mktmpdir("nested-config") do |dir|
      config_dir = File.join(dir, "collection-graph", "config")
      transform_dir = File.join(config_dir, "data", "transforms")
      FileUtils.mkdir_p(transform_dir)
      FileUtils.mkdir_p(File.join(dir, "model"))
      FileUtils.cp(graph_path, File.join(dir, "model", "collection-graph.yaml"))
      File.write(File.join(transform_dir, "nested.yaml"), <<~YAML)
        id: nested-concepts
        version: "1"
        steps:
          - type: select
            query:
              kind: document
          - type: derive_nodes
            relation_type: derived-from
            template:
              id:
                function: concat
                arguments:
                  - literal: "concept:"
                  - path: node.id
              kind:
                literal: concept
              title:
                path: node.title
      YAML
      nested_config = File.join(config_dir, "site.yml")
      File.write(
        nested_config,
        File.read(config_path)
          .sub("data/transforms/derive-schema-concepts.yaml",
               "data/transforms/nested.yaml")
          .sub("derive-schema-concepts", "nested-concepts"),
      )

      pipeline = described_class.load(config_path: nested_config)
      expect(pipeline.config_root).to eq(config_dir)
      expect(pipeline.root).to eq(File.expand_path(dir))

      summary = pipeline.plan(output: "site_spa")

      expect(summary).to be_valid
      expect(summary.transforms).to eq(["nested-concepts"])
      expect(
        pipeline.effective_graph.resolve("concept:document:iso-10303-41"),
      ).not_to be_nil
    end
  end

  it "fails before writing when the declaration file is missing" do
    config = config_with_transform(
      name: "derive-schema-concepts",
      version: "1",
      file: "data/transforms/does-not-exist.yaml",
    )
    expect_failure_before_write(
      config, loaded_graph, ["transform_not_found"]
    )
  end

  it "fails before writing when the transform reference has no file" do
    config = config_with_transform(
      name: "derive-schema-concepts", version: "1", file: "",
    )
    expect_failure_before_write(
      config, loaded_graph, ["missing_transform_file"]
    )
  end

  it "fails before writing on an invalid transform declaration" do
    Dir.mktmpdir("invalid-transform") do |dir|
      File.write(File.join(dir, "broken.yaml"), <<~YAML)
        id: broken
        version: "1"
        steps: []
      YAML
      config = config_with_transform(
        name: "broken", version: "1", file: "broken.yaml",
      )
      expect_failure_before_write(
        config, loaded_graph, ["invalid_transform"], config_root: dir
      )
    end
  end

  it "reports mismatched id and version before writing" do
    config = config_with_transform(
      name: "other-transform",
      version: "2",
      file: "data/transforms/derive-schema-concepts.yaml",
    )
    expect_failure_before_write(
      config, loaded_graph,
      ["transform_id_mismatch", "transform_version_mismatch"]
    )
  end

  it "reports an unknown operator before writing" do
    Dir.mktmpdir("unknown-operator") do |dir|
      File.write(File.join(dir, "operator.yaml"), <<~YAML)
        id: unknown-operator
        version: "1"
        steps:
          - type: operator
            operator: not-registered
      YAML
      config = config_with_transform(
        name: "unknown-operator", version: "1", file: "operator.yaml",
      )
      expect_failure_before_write(
        config, loaded_graph, ["unknown_transform_operator"],
        config_root: dir
      )
    end
  end

  it "reports a missing required parameter before writing" do
    Dir.mktmpdir("required-parameter") do |dir|
      File.write(File.join(dir, "needs-param.yaml"), <<~YAML)
        id: needs-param
        version: "1"
        parameters:
          - name: target
            type: string
            required: true
        steps:
          - type: select
            query:
              kind: document
      YAML
      config = config_with_transform(
        name: "needs-param", version: "1", file: "needs-param.yaml",
      )
      expect_failure_before_write(
        config, loaded_graph, ["missing_transform_parameter"],
        config_root: dir
      )
    end
  end

  it "reports execution failures before writing" do
    Dir.mktmpdir("failing-transform") do |dir|
      File.write(File.join(dir, "failing.yaml"), <<~YAML)
        id: failing-transform
        version: "1"
        steps:
          - type: select
            query:
              kind: document
          - type: filter
            condition:
              function: not-a-builtin
              arguments:
                - literal: x
      YAML
      config = config_with_transform(
        name: "failing-transform", version: "1", file: "failing.yaml",
      )
      expect_failure_before_write(
        config, loaded_graph, ["unknown_transform_function"],
        config_root: dir
      )
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
