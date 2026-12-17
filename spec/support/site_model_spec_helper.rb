# frozen_string_literal: true

# Minimal helper for the model-driven site output specs. The SiteModel and
# its serializers are self-contained models; these specs do not need the
# flavor matrix that spec_helper loads.
require_relative "../../lib/metanorma/document"
require "json"
require_relative "collection_spec_helper"

module SiteModelSpecHelpers
  def site_section_graph
    nodes = [
      collection_node("pub", "publication", "Demo Publication"),
      collection_node("ed-1", "edition", "First edition",
                      canonical: "urn:demo:pub:ed-1",
                      variant: collection_variant(edition: "1",
                                                  locale: "en")),
      collection_node("part-a", "part", "Part A"),
      collection_node("section-1", "section", "Scope"),
      collection_node("clause-1", "clause", "Purpose",
                      variant: collection_variant(edition: "1",
                                                  locale: "en"),
                      metadata: {
                        "status" => "normative",
                        "description" => "The purpose of the demo.",
                      }),
      collection_node("clause-2", "clause", "Terms",
                      variant: collection_variant(edition: "1",
                                                  locale: "en"),
                      metadata: { "status" => "informative" }),
      collection_node("section-2", "section", "Normative references"),
      collection_node("clause-3", "clause", "Cited documents",
                      aliases: ["clause-cited"],
                      variant: collection_variant(edition: "1",
                                                  locale: "en"),
                      metadata: { "status" => "normative" }),
      collection_node("figure-1", "figure", "Overview figure",
                      metadata: { "status" => "normative" }),
    ]
    relations = [
      collection_relation("contains", "pub", "ed-1", order: 1, role: "body"),
      collection_relation("contains", "ed-1", "part-a", order: 1,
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

  def site_clause_view(name: "clauses")
    Metanorma::Document::Collection::View.new(
      name: name,
      query: Metanorma::Document::Collection::NodeQuery.new(kind: "clause"),
    )
  end

  def site_section_view(name: "sections")
    Metanorma::Document::Collection::View.new(
      name: name,
      query: Metanorma::Document::Collection::NodeQuery.new(kind: "section"),
    )
  end

  def site_layout(name: "pages", strategy: "one-entry-per-route",
                  path_template: "{kind}/{slug}.html", group_by: nil)
    Metanorma::Document::Collection::OutputLayout.new(
      name: name,
      strategy: strategy,
      path_template: path_template,
      group_by: group_by,
    )
  end

  def site_settings(**overrides)
    defaults = {
      base_url: "https://example.org/docs",
      base_path: "/docs",
      start_route: "clause/clause-1.html",
      metadata: {
        "title" => "PDFA Site",
        "description" => "PDF Association documents",
        "keywords" => %w[PDF PDFA],
      },
      redirects: [
        Metanorma::Document::Collection::Redirect.new(
          from: "old.html", to: "clause/clause-1.html", status: 301,
        ),
      ],
    }
    Metanorma::Document::Collection::SiteSettings.new(
      **defaults, **overrides,
    )
  end

  def build_site_model(graph: site_section_graph, view: site_clause_view,
                       layout: site_layout, site: site_settings,
                       **)
    Metanorma::Document::SiteModel.build(
      graph: graph, view: view, layout: layout, site: site, **,
    )
  end
end

RSpec.configure do |config|
  config.include SiteModelSpecHelpers
end
