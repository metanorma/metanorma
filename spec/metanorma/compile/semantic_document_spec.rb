# frozen_string_literal: true

require_relative "../../spec_helper"
require "leptris"
require "metanorma/compile/semantic_document"

module SemanticDocumentSpec
  class Doc < Lutaml::Model::Serializable
    attribute :title, :string

    xml do
      element "doc"
      map_element "title", to: :title
    end
  end
end

RSpec.describe Metanorma::Compile::SemanticDocument do
  let(:model) { SemanticDocumentSpec::Doc.new(title: "A & B") }
  let(:semantic) do
    described_class.new("source text", model, nil)
  end

  it "derives its work-root digest from the source, not the model" do
    expect(semantic.digest).to eq(Digest::SHA256.hexdigest("source text"))
  end

  it "serializes the model only when semantic XML is requested" do
    expected = model.to_xml(declaration: true, encoding: "UTF-8",
                            escape_entities: true, indent: 0)

    expect(semantic.to_xml).to eq(expected)
    expect(semantic.to_xml).to equal(semantic.to_xml)
  end

  it "builds a native document and a declared Moxml wrapper over it" do
    native = semantic.native_document
    wrapped = semantic.document

    expect(native).to be_a(Leptris::XML::Document)
    expect(wrapped).to be_a(Moxml::Wrappers::Document)
    expect(wrapped.root.name).to eq("doc")
    expect(wrapped.to_xml).to include(
      '<?xml version="1.0" encoding="UTF-8"?>',
      "<title>A &amp; B</title>",
    )
  end

  it "builds the native DOM without serializing semantic XML when the plan bridge is available" do
    skip "LutaML plan document bridge unavailable" unless
      defined?(Lutaml::Xml::Leptris::PlanSerializer) &&
        Lutaml::Xml::Leptris::PlanSerializer.respond_to?(:call_document)

    native = semantic.native_document

    expect(native).to be_a(Leptris::XML::Document)
    expect(semantic.to_xml_materialized?).to be(false)
  end

  it "tracks an asynchronous semantic XML consumer" do
    expect(semantic.xml_consumer_pending?).to be(false)

    semantic.mark_xml_consumer!
    expect(semantic.xml_consumer_pending?).to be(true)

    semantic.to_xml

    expect(semantic.xml_consumer_pending?).to be(false)
    expect(semantic.to_xml_materialized?).to be(true)
  end

  it "releases the model after the presentation pass" do
    expect(semantic.to_xml).to include("<title>A &amp; B</title>")

    semantic.release_model!

    expect(semantic.model).to be_nil
    expect(semantic.to_xml).to include("<title>A &amp; B</title>")
  end
end
