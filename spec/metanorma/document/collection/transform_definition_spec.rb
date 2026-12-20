# frozen_string_literal: true

require_relative "../../../support/transform_spec_helper"

RSpec.describe Metanorma::Document::Collection::TransformDefinition do
  let(:definition_path) do
    File.expand_path("../../../../data/transforms/derive-schema-concepts.yaml",
                     __dir__)
  end

  it "loads and validates a declarative transform file" do
    result = Metanorma::Document::Collection::TransformLoader.load_file(definition_path)

    expect(result).to be_valid
    expect(result.definition.id).to eq("derive-schema-concepts")
    expect(result.definition.version).to eq("1")
    expect(result.definition.parameters.map(&:name)).to eq(["suffix"])
    expect(result.definition.steps.map(&:type)).to eq(%w[select derive_nodes])
  end

  it "round-trips YAML and JSON without hand-written serialization" do
    definition = described_class.from_yaml(
      File.read(definition_path),
    )
    from_json = described_class.from_json(
      definition.to_json,
    )

    expect(from_json.id).to eq(definition.id)
    expect(from_json.steps.map(&:type)).to eq(definition.steps.map(&:type))
    expect(from_json.steps.last.template.metadata.map(&:key)).to eq(
      definition.steps.last.template.metadata.map(&:key),
    )
  end

  it "reports missing required parameters at execution validation" do
    definition = described_class.new(
      id: "needs-param",
      parameters: [
        Metanorma::Document::Collection::TransformParameter.new(
          name: "locale", required: true,
        ),
      ],
      steps: [
        Metanorma::Document::Collection::TransformStep.new(
          type: "select",
          query: Metanorma::Document::Collection::NodeQuery.new(kind: "document"),
        ),
      ],
    )

    result = definition.validate(parameter_values: {})

    expect(result.errors.map(&:code)).to include("missing_transform_parameter")
  end

  it "rejects unknown step types and unsupported model contracts" do
    definition = described_class.new(
      id: "bad-transform",
      input: "other-model",
      steps: [
        Metanorma::Document::Collection::TransformStep.new(type: "mystery"),
      ],
    )

    codes = definition.validate.errors.map(&:code)
    expect(codes).to include("unsupported_transform_input", "invalid_step")
  end

  it "loads references through RenderingConfiguration" do
    config = Metanorma::Document::Collection::RenderingConfiguration.from_yaml(<<~YAML)
      schema_version: "1"
      collection: demo
      transforms:
        - name: derive-schema-concepts
          version: "1"
          file: data/transforms/derive-schema-concepts.yaml
          parameters:
            suffix: concept
    YAML

    expect(config.transforms.first.name).to eq("derive-schema-concepts")
    expect(config.transforms.first.parameters).to eq("suffix" => "concept")
    expect(config.validate).to be_valid
  end

  it "reports a missing transform file reference" do
    config = Metanorma::Document::Collection::RenderingConfiguration.new(
      transforms: [
        Metanorma::Document::Collection::TransformReference.new(
          name: "missing",
        ),
      ],
    )

    expect(config.validate.errors.map(&:code)).to include(
      "missing_transform_file",
    )
  end
end
