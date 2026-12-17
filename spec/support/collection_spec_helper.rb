# frozen_string_literal: true

module CollectionSpecHelpers
  def collection_node(id, kind, title, **options)
    Metanorma::Document::Collection::InformationNode.new(
      id: id,
      kind: kind,
      title: title,
      identity: Metanorma::Document::Collection::Identity.new(
        canonical: options[:canonical] || "urn:demo:#{id}",
        aliases: options[:aliases] || [],
        content_hash: options[:content_hash] || "sha256:#{id}",
      ),
      variant: options[:variant],
      metadata: options[:metadata] || {},
      source_bindings: options[:source_bindings] || [],
      payload: options[:payload],
    )
  end

  def collection_relation(type, from, to, order: nil, role: nil, metadata: {})
    Metanorma::Document::Collection::Relation.new(
      type: type,
      from: from,
      to: to,
      order: order,
      role: role,
      metadata: metadata,
    )
  end

  def collection_variant(**fields)
    Metanorma::Document::Collection::Variant.new(**fields)
  end

  def collection_section_graph
    nodes = [
      collection_node("pub", "publication", "Demo Publication",
                      canonical: "urn:demo:pub"),
      collection_node("ed", "edition", "First edition",
                      canonical: "urn:demo:pub:ed1",
                      variant: collection_variant(edition: "1",
                                                  locale: "en")),
      collection_node("part-a", "part", "Part A"),
      collection_node("section-1", "section", "Scope"),
      collection_node("clause-1", "clause", "Purpose",
                      metadata: { "status" => "normative",
                                  "topic" => "scope" }),
      collection_node("clause-2", "clause", "Terms",
                      metadata: { "status" => "informative",
                                  "topic" => "terms" }),
      collection_node("section-2", "section", "Normative references"),
      collection_node("clause-3", "clause", "Cited documents",
                      aliases: ["clause-cited"],
                      metadata: { "status" => "normative",
                                  "topic" => "references" }),
      collection_node("figure-1", "figure", "Overview figure",
                      metadata: { "status" => "normative" }),
    ]
    relations = [
      collection_relation("contains", "pub", "ed", order: 1, role: "body"),
      collection_relation("contains", "ed", "part-a", order: 1,
                                                      role: "body"),
      collection_relation("contains", "part-a", "section-1", order: 1,
                                                             role: "body"),
      collection_relation("contains", "section-1", "clause-1", order: 1,
                                                               role: "body"),
      collection_relation("contains", "section-1", "clause-2", order: 2,
                                                               role: "body"),
      collection_relation("contains", "part-a", "section-2", order: 2,
                                                             role: "body"),
      collection_relation("contains", "section-2", "clause-3", order: 1,
                                                               role: "body"),
      collection_relation("contains", "section-1", "figure-1", order: 3,
                                                               role: "figure"),
      collection_relation("xref", "clause-1", "clause-2"),
      collection_relation("normative-reference", "clause-3", "clause-1"),
    ]
    Metanorma::Document::Collection::Graph.new(nodes: nodes,
                                               relations: relations)
  end

  def collection_variant_graph
    nodes = [
      collection_node("term-en", "term", "Term (en)",
                      canonical: "urn:demo:term:1",
                      variant: collection_variant(locale: "en",
                                                  script: "Latn"),
                      content_hash: "sha256:term-en"),
      collection_node("term-fr", "term", "Terme (fr)",
                      canonical: "urn:demo:term:1",
                      variant: collection_variant(locale: "fr",
                                                  script: "Latn"),
                      content_hash: "sha256:term-fr"),
      collection_node("term-es", "term", "Termino (es)",
                      canonical: "urn:demo:term:1",
                      variant: collection_variant(locale: "es"),
                      content_hash: "sha256:term-es"),
    ]
    Metanorma::Document::Collection::Graph.new(nodes: nodes)
  end

  def collection_adapter_fixture_dir
    File.expand_path("../fixtures/collection/adapter/manifest", __dir__)
  end
end

RSpec.configure do |config|
  config.include CollectionSpecHelpers
end
