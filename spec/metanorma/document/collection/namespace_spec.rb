# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Collection do
  let(:collection) { described_class }

  it "is autoloaded from Metanorma::Document" do
    expect(defined?(described_class)).to be_truthy
  end

  it "aliases Node to InformationNode" do
    expect(collection::Node).to be(collection::InformationNode)
  end

  it "defines model classes as Lutaml::Model::Serializable subclasses" do
    model_names = %i[Identity Variant SourceBinding PayloadReference
                     InformationNode Relation Diagnostic ValidationResult
                     Graph MergeResult Entry ContextNode OutgoingLink
                     NodeQuery Predicate View OutputLayout Envelope
                     LayoutResult SourceResult SourceManifest ManifestEntry
                     RenderingConfiguration SourceConfig Parameter
                     OutputConfig SiteSettings RoutingPolicy Redirect
                     ExtensionReference ProfileReference]
    model_names.each do |name|
      expect(collection.const_get(name))
        .to be < Lutaml::Model::Serializable
    end
  end

  it "defines the adapter classes and interface" do
    expect(collection::SourceAdapter).to be < Object
    expect(collection::ManifestAdapter).to be < collection::SourceAdapter
  end

  it "does not hand-roll serialization on its models" do
    model_names = %i[InformationNode Relation Graph Entry NodeQuery View
                     OutputLayout RenderingConfiguration]
    serialization_methods = %i[to_h from_h to_hash from_hash to_json
                               from_json]
    model_names.each do |name|
      methods = collection.const_get(name).instance_methods(false)
      expect(serialization_methods & methods).to be_empty
    end
  end

  describe "information node serialization" do
    let(:node) do
      collection_node(
        "clause-1", "clause", "Purpose",
        canonical: "urn:demo:pub:clause-1",
        aliases: %w[clause-purpose demo-1],
        content_hash: "sha256:abc",
        variant: collection_variant(edition: "4.10.0", locale: "en",
                                    script: "Latn", language: "eng",
                                    stage: "published", amendment: "1",
                                    direction: "ltr"),
        metadata: { "status" => "normative", "nested" => { "k" => 1 } },
        source_bindings: [
          collection_binding("documents/demo.adoc", locator: "clause-1"),
        ],
        payload: collection_payload("clause-1")
      )
    end

    it "round-trips identity and variant through YAML" do
      parsed = collection::InformationNode.from_yaml(node.to_yaml)
      expect([parsed.id, parsed.kind, parsed.title])
        .to eq(%w[clause-1 clause Purpose])
      expect(parsed.identity.canonical).to eq("urn:demo:pub:clause-1")
      expect(parsed.identity.aliases).to eq(%w[clause-purpose demo-1])
      expect(parsed.identity.content_hash).to eq("sha256:abc")
      expect(parsed.variant.edition).to eq("4.10.0")
      expect(parsed.variant.locale).to eq("en")
      expect(parsed.variant.stage).to eq("published")
      expect(parsed.variant.amendment).to eq("1")
      expect(parsed.metadata).to eq(
        "status" => "normative", "nested" => { "k" => 1 },
      )
    end

    it "round-trips provenance and payload through YAML" do
      parsed = collection::InformationNode.from_yaml(node.to_yaml)
      binding = parsed.source_bindings.first
      expect(binding.path).to eq("documents/demo.adoc")
      expect(binding.locator).to eq("clause-1")
      expect(parsed.payload.family).to eq("metanorma-document")
      expect(parsed.payload.ref).to eq("clause-1")
    end

    it "round-trips through JSON" do
      parsed = collection::InformationNode.from_json(node.to_json)
      expect(parsed.id).to eq("clause-1")
      expect(parsed.identity.aliases).to eq(%w[clause-purpose demo-1])
      expect(parsed.variant.locale).to eq("en")
      expect(parsed.metadata["nested"]).to eq("k" => 1)
      expect(parsed.payload.ref).to eq("clause-1")
    end
  end

  describe "relation model" do
    it "classifies structural, reference, derivation, attachment and lifecycle types" do
      structural = collection_relation("contains", "a", "b")
      reference = collection_relation("xref", "a", "b")
      derivation = collection_relation("derived-from", "a", "b")
      attachment = collection_relation("attachment-of", "a", "b")
      lifecycle = collection_relation("supersedes", "a", "b")

      expect(structural).to be_structural
      expect(structural).not_to be_reference
      expect(reference).to be_reference
      expect(derivation).to be_derivation
      expect(attachment).to be_attachment
      expect(lifecycle).to be_lifecycle
    end

    it "round-trips relation metadata" do
      relation = collection_relation("spine", "pub", "ed", order: 2,
                                                           role: "body")
      parsed = collection::Relation.from_yaml(relation.to_yaml)
      expect(parsed.type).to eq("spine")
      expect(parsed.from).to eq("pub")
      expect(parsed.to).to eq("ed")
      expect(parsed.order).to eq(2)
      expect(parsed.role).to eq("body")
    end
  end

  describe "diagnostic model" do
    it "round-trips diagnostics and validation results" do
      diagnostic = collection::Diagnostic.new(
        code: "duplicate_identity", severity: "error",
        message: "Duplicate identity", subject: "urn:demo:pub",
        details: { "node_ids" => %w[a b] }
      )
      result = collection::ValidationResult.new(diagnostics: [diagnostic])

      parsed = collection::ValidationResult.from_yaml(result.to_yaml)
      expect(parsed.codes).to eq(["duplicate_identity"])
      expect(parsed.errors.first.details["node_ids"]).to eq(%w[a b])
      expect(parsed).not_to be_valid
    end
  end

  def collection_binding(path, locator: nil)
    collection::SourceBinding.new(
      adapter: "manifest", root: "/tmp/demo", path: path,
      locator: locator, revision: "abc123", line: 4
    )
  end

  def collection_payload(ref)
    collection::PayloadReference.new(
      family: "metanorma-document", ref: ref,
      media_type: "application/xml", digest: "sha256:def"
    )
  end
end
