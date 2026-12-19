# frozen_string_literal: true

require_relative "../../support/site_model_spec_helper"

RSpec.describe Metanorma::Document::SiteModel do
  let(:collection) { Metanorma::Document::Collection }
  let(:graph) { site_section_graph }
  let(:model) { build_site_model(graph: graph) }

  def redirect(from, to, status: 301)
    collection::Redirect.new(from: from, to: to, status: status)
  end

  def flatten_routes(navigation)
    navigation.flat_map do |tree|
      tree.entries.flat_map do |entry|
        [entry.route, *flatten_entry_routes(entry.children)]
      end
    end
  end

  def flatten_entry_routes(entries)
    entries.flat_map do |entry|
      [entry.route, *flatten_entry_routes(entry.children)]
    end
  end

  describe "routes from the layout and routing policy" do
    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "builds deterministic routes, files and derived context" do
      expect(model).to be_valid
      expect(model.error_codes).to be_empty
      expect(model.view_name).to eq("clauses")
      expect(model.layout_name).to eq("pages")

      expect(model.routes.map(&:path)).to eq(
        %w[/docs/clause/clause-1.html
           /docs/clause/clause-2.html
           /docs/clause/clause-3.html],
      )
      expect(model.routes.map(&:file_path)).to eq(
        %w[clause/clause-1.html clause/clause-2.html
           clause/clause-3.html],
      )
      expect(model.routes.map(&:entry_ids)).to eq(
        [%w[clause-1], %w[clause-2], %w[clause-3]],
      )
      expect(model.routes.first.title).to eq("Purpose")
      expect(model.routes.first.kind).to eq("clause")
      expect(model.routes.first.variant).to eq("edition=1,locale=en")
      expect(model.routes.first.locale).to eq("en")
      expect(model.routes.first.edition).to eq("1")
      expect(model.routes.first.layout_path).to eq("clause/clause-1.html")
      expect(model.routes.first.data_chunk)
        .to eq("data/docs-clause-clause-1-html.json")
      expect(model.routes.first.canonical).to be(true)
      expect(model.routes.first.canonical_url)
        .to eq("https://example.org/docs/clause/clause-1.html")
      expect(model.routes.first.aliases).to eq(["/docs/old.html"])

      entries = model.view_entries
      expect(entries.map(&:id)).to eq(%w[clause-1 clause-2 clause-3])
      first = entries.first
      expect(first.route).to eq("/docs/clause/clause-1.html")
      expect(first.title).to eq("Purpose")
      expect(first.node_type).to eq("clause")
      expect(first.address).to eq("urn:demo:pub#clause-1")
      expect(first.anchor).to eq("clause-1")
      expect(first.numbering).to eq("1.1.1.1")
      expect(first.level).to eq(4)
      expect(first.parent_id).to eq("section-1")
      expect(first.ancestors).to eq(%w[pub ed-1 part-a section-1])
      expect(first.breadcrumb.map(&:id))
        .to eq(%w[pub ed-1 part-a section-1 clause-1])
      expect(first.breadcrumb.last.route)
        .to eq("/docs/clause/clause-1.html")
      expect(first.description).to eq("The purpose of the demo.")
      expect(first.canonical_identity).to eq("urn:demo:clause-1")

      expect(model.route_for_entry("clause-2").path)
        .to eq("/docs/clause/clause-2.html")
      expect(model.route_by_path("/docs/clause/clause-3.html").kind)
        .to eq("clause")
      expect(model.entry("clause-3").title).to eq("Cited documents")
      expect(model.entries_for_route(model.routes.first).map(&:id))
        .to eq(["clause-1"])
    end

    it "resolves routed links and keeps structural links unrouted" do
      first = model.entry("clause-1")
      expect(first.links.map { |link| [link.type, link.target, link.route] })
        .to eq([["xref", "clause-2", "/docs/clause/clause-2.html"]])
      expect(first.links.first.title).to eq("Terms")

      third = model.entry("clause-3")
      expect(third.links.map do |link|
        [link.type, link.target, link.route]
      end).to eq([["normative-reference", "clause-1",
                   "/docs/clause/clause-1.html"]])
    end

    it "derives metadata, start route and canonical URLs" do
      meta = model.metadata
      expect([meta.title, meta.description, meta.site_name,
              meta.language, meta.direction]).to eq(
                ["PDFA Site", "PDF Association documents", "PDFA Site",
                 "en", "ltr"],
              )
      expect(meta.base_url).to eq("https://example.org/docs")
      expect(meta.base_path).to eq("/docs")
      expect(meta.start_route).to eq("/docs/clause/clause-1.html")
      expect(meta.keywords).to eq(%w[PDF PDFA])
      expect(meta.href_for("assets/site.css"))
        .to eq("/docs/assets/site.css")
    end

    it "derives navigation trees from the graph spine and entries" do
      expect(model.navigation.map(&:id)).to eq(["clauses"])
      tree = model.navigation.first
      expect(tree.title).to eq("PDFA Site")
      root = tree.entries.first
      expect([root.label, root.route]).to eq(["Demo Publication", nil])
      edition = root.children.first
      expect([edition.label, edition.route])
        .to eq(["First edition", nil])
      part = edition.children.first
      expect(part.label).to eq("Part A")
      expect(part.children.map(&:label))
        .to eq(["Scope", "Normative references"])
      scope = part.children.first
      expect(scope.children.map do |entry|
        [entry.label, entry.route]
      end).to eq([
                   ["Purpose", "/docs/clause/clause-1.html"],
                   ["Terms", "/docs/clause/clause-2.html"],
                 ])
      references = part.children.last
      expect(references.children.map do |entry|
        [entry.label, entry.route]
      end).to eq([["Cited documents", "/docs/clause/clause-3.html"]])

      routed = flatten_routes(model.navigation).compact
      expect(routed).to include(
        "/docs/clause/clause-1.html",
        "/docs/clause/clause-2.html",
        "/docs/clause/clause-3.html",
      )
    end

    # rubocop:disable-next RSpec/ExampleLength
    it "enriches navigation entries with document metadata" do
      nodes = [
        collection_node("pub", "publication", "Demo Publication"),
        collection_node(
          "doc-1", "document", "Application Note 001",
          variant: collection_variant(edition: "1", locale: "en"),
          metadata: {
            "docidentifier" => "PDFa AN 001:2018 (1.0.0)",
            "doctype" => "application-note",
            "status" => "published",
            "edition" => "1",
            "revdate" => "2018-09-17",
            "description" => "Usage of Black Point Compensation",
          }
        ),
        collection_node(
          "sec-1", "section", "Scope",
          variant: collection_variant(edition: "1", locale: "en")
        ),
      ]
      relations = [
        collection_relation("contains", "pub", "doc-1", order: 1,
                                                        role: "body"),
        collection_relation("contains", "doc-1", "sec-1", order: 1,
                                                          role: "body"),
      ]
      view = collection::View.new(
        name: "pages",
        query: collection::NodeQuery.new(ids: %w[pub doc-1 sec-1]),
      )
      built = build_site_model(
        graph: collection::Graph.new(nodes: nodes, relations: relations),
        view: view,
        layout: site_layout,
        site: site_settings(start_route: "document/doc-1.html"),
      )
      doc = built.navigation.first.entries.first.children.first
      expect(doc.title).to eq("Application Note 001")
      expect(doc.doctype).to eq("application-note")
      expect(doc.identifier).to eq("PDFa AN 001:2018 (1.0.0)")
      expect(doc.status).to eq("published")
      expect(doc.edition).to eq("1")
      expect(doc.date).to eq("2018-09-17")
      expect(doc.description).to eq("Usage of Black Point Compensation")
      section = doc.children.first
      expect(section.title).to eq("Scope")
      expect(section.numbering.to_s).not_to be_empty
    end

    it "keeps unrelated documents in one navigation tree" do
      nodes = [
        collection_node("part-docs", "part", "Documents"),
        collection_node(
          "doc-a", "document", "Doc A",
          variant: collection_variant(edition: "1", locale: "en"),
        ),
        collection_node(
          "doc-b", "document", "Doc B",
          variant: collection_variant(edition: "2", locale: "en"),
        ),
      ]
      relations = [
        collection_relation("contains", "part-docs", "doc-a", order: 1),
        collection_relation("contains", "part-docs", "doc-b", order: 2),
      ]
      view = collection::View.new(
        name: "pages",
        query: collection::NodeQuery.new(ids: %w[part-docs doc-a doc-b]),
      )
      built = build_site_model(
        graph: collection::Graph.new(nodes: nodes, relations: relations),
        view: view,
        layout: site_layout,
        site: site_settings(start_route: nil, redirects: []),
      )
      expect(built.navigation.length).to eq(1)
      children = built.navigation.first.entries.first.children
      expect(children.map(&:title)).to eq(["Doc A", "Doc B"])
    end

    it "collapses repeated breadcrumb titles in static output" do
      nodes = [
        collection_node("part-ref", "part", "PDF Reference"),
        collection_node("doc-ref", "document", "PDF Reference",
                        variant: collection_variant(edition: "1",
                                                    locale: "en")),
        collection_node("sec-scope", "section", "Scope",
                        variant: collection_variant(edition: "1",
                                                    locale: "en")),
      ]
      relations = [
        collection_relation("contains", "part-ref", "doc-ref", order: 1),
        collection_relation("contains", "doc-ref", "sec-scope", order: 1),
      ]
      view = collection::View.new(
        name: "pages",
        query: collection::NodeQuery.new(ids: %w[part-ref doc-ref sec-scope]),
      )
      built = build_site_model(
        graph: collection::Graph.new(nodes: nodes, relations: relations),
        view: view,
        layout: site_layout,
        site: site_settings(start_route: nil, redirects: []),
      )
      section = built.entry("sec-scope")
      expect(section.breadcrumb.map(&:title))
        .to eq(["PDF Reference", "PDF Reference", "Scope"])
      page = Metanorma::Document::SiteModel::StaticSerializer
        .new(built).emit.file("section/sec-scope.html").content
      expect(page).to include(
        '<li><a href="/docs/document/doc-ref.html">PDF Reference</a></li>',
      )
      expect(page).not_to include(
        '<li><a href="/docs/part/part-ref.html">PDF Reference</a></li>',
      )
    end

    it "derives variant indexes from entry variant scopes" do
      expect(model.variants.map(&:name)).to eq(%w[edition locale])
      edition = model.variants.find { |index| index.name == "edition" }
      expect(edition.label).to eq("Edition")
      expect(edition.values.map do |value|
        [value.value, value.default, value.route]
      end).to eq([["1", true, "/docs/clause/clause-1.html"]])
      locale = model.variants.find { |index| index.name == "locale" }
      expect(locale.values.first.value).to eq("en")
    end

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "derives search entries, sitemap, robots and not-found metadata" do
      expect(model.search.documents.map(&:id))
        .to eq(%w[clause-1 clause-2 clause-3])
      first = model.search.documents.first
      expect(first.route).to eq("/docs/clause/clause-1.html")
      expect(first.title).to eq("Purpose")
      expect(first.kind).to eq("clause")
      expect(first.excerpt).to eq("The purpose of the demo.")
      expect(first.headings).to include("Demo Publication", "Purpose")
      expect(first.facets["kind"]).to eq(["clause"])
      expect(first.facets["view"]).to eq(["clauses"])
      expect(model.search.facets["kind"]).to eq(["clause"])
      expect(model.search.facets["locale"]).to eq(["en"])

      expect(model.sitemap.entries.map(&:path))
        .to eq(model.routes.map(&:path))
      expect(model.sitemap.entries.first.url)
        .to eq("https://example.org/docs/clause/clause-1.html")
      expect(model.robots.user_agent).to eq("*")
      expect(model.robots.sitemap_url)
        .to eq("https://example.org/docs/sitemap.xml")
      expect(model.not_found.route).to eq("/docs/404.html")
      expect(model.not_found.file_path).to eq("404.html")

      expect(model.structured_data.to_json).to include(
        "\"@context\":\"https://schema.org\"",
      )
      expect(model.structured_data.name).to eq("PDFA Site")
      expect(model.structured_data.url).to eq("https://example.org/docs")
      expect(model.structured_data.keywords).to eq(%w[PDF PDFA])
    end

    it "derives redirects and aliases from site settings" do
      expect(model.redirects.map do |redirect|
        [redirect.from, redirect.to, redirect.status]
      end).to eq([["/docs/old.html", "/docs/clause/clause-1.html", 301]])
      expect(model.routes.first.aliases).to eq(["/docs/old.html"])
    end

    it "supports html extension style indexify and a start route" do
      layout = site_layout(name: "single", strategy: "single-publication",
                           path_template: "index.html")
      site = site_settings(
        start_route: "index.html",
        redirects: [],
        routing_policy: collection::RoutingPolicy.new(
          html_extension_style: "indexify", trailing_slash: true,
        ),
      )
      indexified = build_site_model(layout: layout, site: site)

      expect(indexified).to be_valid
      expect(indexified.routes.first.path).to eq("/docs/")
      expect(indexified.routes.first.file_path).to eq("index.html")
      expect(indexified.routes.first.entry_ids)
        .to eq(%w[clause-1 clause-2 clause-3])
      expect(indexified.metadata.start_route).to eq("/docs/")
      expect(indexified.not_found.route).to eq("/docs/404/")
      expect(indexified.not_found.file_path).to eq("404/index.html")
    end

    it "supports html extension style drop" do
      site = site_settings(
        start_route: "clause/clause-1",
        redirects: [],
        routing_policy: collection::RoutingPolicy.new(
          html_extension_style: "drop",
        ),
      )
      dropped = build_site_model(site: site)

      expect(dropped).to be_valid
      expect(dropped.routes.map(&:path)).to eq(
        %w[/docs/clause/clause-1 /docs/clause/clause-2
           /docs/clause/clause-3],
      )
      expect(dropped.routes.map(&:file_path)).to eq(
        %w[clause/clause-1 clause/clause-2 clause/clause-3],
      )
      expect(dropped.metadata.start_route).to eq("/docs/clause/clause-1")
    end

    it "supports trailing slash policy for extensionless routes" do
      site = site_settings(
        start_route: "clause/clause-1",
        redirects: [],
        routing_policy: collection::RoutingPolicy.new(
          html_extension_style: "drop", trailing_slash: true,
        ),
      )
      slashed = build_site_model(site: site)
      expect(slashed).to be_valid
      expect(slashed.routes.first.path).to eq("/docs/clause/clause-1/")
      expect(slashed.routes.first.file_path).to eq("clause/clause-1")
    end
  end

  describe "views at arbitrary node grain and shared layout semantics" do
    def route_ids(view:, layout: site_layout)
      built = build_site_model(
        view: view, layout: layout,
        site: site_settings(start_route: nil, redirects: [])
      )
      expect(built).to be_valid
      built
    end

    it "selects entries at publication, section, clause and figure grain" do
      publication = route_ids(
        view: collection::View.new(
          name: "publication",
          query: collection::NodeQuery.new(kind: "publication"),
        ),
      )
      expect(publication.routes.map(&:entry_ids)).to eq([["pub"]])
      expect(publication.routes.first.path).to eq("/docs/publication/pub.html")

      sections = route_ids(view: site_section_view)
      expect(sections.routes.map(&:entry_ids))
        .to eq([["section-1"], ["section-2"]])
      expect(sections.view_entries.map(&:id))
        .to eq(%w[section-1 section-2])

      figures = route_ids(
        view: collection::View.new(
          name: "figures",
          query: collection::NodeQuery.new(kind: "figure"),
        ),
      )
      expect(figures.routes.map(&:entry_ids)).to eq([["figure-1"]])

      clauses = route_ids(view: site_clause_view)
      expect(clauses.routes.map(&:entry_ids))
        .to eq([["clause-1"], ["clause-2"], ["clause-3"]])
    end

    it "selects entries by predicate and explicit identity/alias set" do
      normative = build_site_model(
        view: collection::View.new(
          name: "normative",
          query: collection::NodeQuery.new(
            kind: "clause",
            metadata: { "status" => "normative" },
          ),
        ),
        site: site_settings(start_route: nil, redirects: []),
      )
      expect(normative.routes.map(&:entry_ids))
        .to eq([["clause-1"], ["clause-3"]])
      expect(normative.error_codes).to include("unresolved_internal_link")

      aliased = build_site_model(
        view: collection::View.new(
          name: "cited",
          query: collection::NodeQuery.new(ids: ["clause-cited"]),
        ),
        site: site_settings(start_route: nil, redirects: []),
      )
      expect(aliased.routes.map(&:entry_ids)).to eq([["clause-3"]])
      expect(aliased.view_entries.first.title).to eq("Cited documents")
      expect(aliased.error_codes).to include("unresolved_internal_link")
    end

    it "maps the same view through grouped and file layouts" do
      grouped = route_ids(
        view: site_clause_view,
        layout: site_layout(name: "grouped", strategy: "grouped",
                            group_by: "parent",
                            path_template: "sections/{group}/index.html"),
      )
      expect(grouped.routes.map(&:path)).to eq(
        %w[/docs/sections/section-1/index.html
           /docs/sections/section-2/index.html],
      )
      expect(grouped.routes.map(&:entry_ids))
        .to eq([%w[clause-1 clause-2], %w[clause-3]])
      expect(grouped.view_entries.map(&:id))
        .to eq(%w[clause-1 clause-2 clause-3])

      per_file = route_ids(
        view: site_section_view,
        layout: site_layout(name: "files",
                            strategy: "one-entry-per-file",
                            path_template: "{ancestor_path}/{id}.html"),
      )
      expect(per_file.routes.map(&:file_path)).to eq(
        %w[pub/ed-1/part-a/section-1.html
           pub/ed-1/part-a/section-2.html],
      )
    end

    it "does not duplicate or slice node content across entries" do
      grouped = route_ids(
        view: site_clause_view,
        layout: site_layout(name: "grouped", strategy: "grouped",
                            group_by: "parent",
                            path_template: "sections/{group}/index.html"),
      )
      ids = grouped.view_entries.map(&:id)
      expect(ids.uniq).to eq(ids)
      expect(grouped.routes.flat_map(&:entry_ids).sort).to eq(ids.sort)
      expect(grouped.view_entries.map(&:title))
        .to eq(%w[Purpose Terms Cited\ documents])
      expect(grouped.view_entries.map(&:node_type)).to all(eq("clause"))
    end

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "derives per-variant navigation trees and variant values" do
      variants = collection_variant_graph
      view = collection::View.new(
        name: "terms",
        query: collection::NodeQuery.new(kind: "term"),
      )
      layout = site_layout(path_template: "terms/{slug}.html")
      built = build_site_model(
        graph: variants, view: view, layout: layout,
        site: site_settings(start_route: nil, redirects: [])
      )

      expect(built).to be_valid
      expect(built.routes.map(&:path)).to eq(
        %w[/docs/terms/term-en.html /docs/terms/term-fr.html
           /docs/terms/term-es.html],
      )
      expect(built.navigation.length).to eq(4)
      ids = built.navigation.map(&:id)
      expect(ids).to include("terms", "terms-locale-fr-script-latn",
                             "terms-locale-es")
      variant_tree = built.navigation.find do |tree|
        tree.id == "terms-locale-fr-script-latn"
      end
      expect(variant_tree.variant).to eq("locale=fr,script=Latn")
      expect(variant_tree.entries.map(&:route))
        .to eq(["/docs/terms/term-fr.html"])

      locale = built.variants.find { |index| index.name == "locale" }
      expect(locale.values.map(&:value)).to eq(%w[en fr es])
      expect(locale.values.map(&:route)).to include(
        "/docs/terms/term-en.html", "/docs/terms/term-fr.html",
        "/docs/terms/term-es.html"
      )
      expect(locale.values.first.default).to be(true)
      expect(locale.values.map(&:default).count(true)).to eq(1)

      en_route = built.routes.find { |route| route.path.include?("term-en") }
      expect(en_route.alternates.map(&:hreflang)).to eq(%w[en es fr])
      expect(en_route.alternates.map(&:path)).to include(
        "/docs/terms/term-fr.html", "/docs/terms/term-es.html"
      )
    end

    it "supports different view and layout choices over the same graph" do
      clauses = build_site_model(graph: graph, view: site_clause_view,
                                 layout: site_layout)
      sections = build_site_model(
        graph: graph,
        view: site_section_view,
        layout: site_layout(name: "section-pages",
                            path_template: "{kind}/{slug}.html"),
        site: site_settings(start_route: nil, redirects: []),
      )

      expect(clauses.routes.map(&:path).length).to eq(3)
      expect(sections.routes.map(&:path).length).to eq(2)
      expect(clauses.view_entries.map(&:node_type)).to all(eq("clause"))
      expect(sections.view_entries.map(&:node_type)).to all(eq("section"))
      expect(clauses.routes.map(&:path))
        .not_to eq(sections.routes.map(&:path))
    end
  end

  describe "diagnostics" do
    def built(**overrides)
      build_site_model(**overrides)
    end

    it "reports an empty view as an error" do
      empty_view = collection::View.new(
        name: "empty",
        query: collection::NodeQuery.new(kind: "nonexistent"),
      )
      empty = built(view: empty_view)
      expect(empty).not_to be_valid
      expect(empty.error_codes).to include("empty_view")
      expect(empty.routes).to be_empty
    end

    it "reports layout path collisions and orphaned entries" do
      collided = built(layout: site_layout(path_template: "{kind}.html"))
      expect(collided).not_to be_valid
      expect(collided.error_codes).to include("path_collision")
      expect(collided.error_codes).to include("orphan_entry")
      expect(collided.routes.map(&:path)).to eq(["/docs/clause.html"])
    end

    it "reports orphan entries from grouped layouts" do
      all_view = collection::View.new(
        name: "all", query: collection::NodeQuery.new,
      )
      grouped = built(
        view: all_view,
        layout: site_layout(name: "grouped", strategy: "grouped",
                            group_by: "parent",
                            path_template: "groups/{group}.html"),
        site: site_settings(start_route: nil, redirects: []),
      )
      expect(grouped).not_to be_valid
      expect(grouped.error_codes).to include("orphan_entry")
    end

    it "reports unresolved internal links for reference relations" do
      only_first = collection::View.new(
        name: "one",
        query: collection::NodeQuery.new(ids: ["clause-1"]),
      )
      unresolved = built(view: only_first)
      expect(unresolved).not_to be_valid
      diagnostic = unresolved.errors.find do |finding|
        finding.code == "unresolved_internal_link"
      end
      expect(diagnostic.subject).to eq("clause-2")
      expect(diagnostic.details["from"]).to eq("clause-1")
      expect(unresolved.entry("clause-1").links.first.route).to be_nil
    end

    it "reports invalid routing policy values" do
      site = site_settings(
        routing_policy: collection::RoutingPolicy.new(
          html_extension_style: "weird",
        ),
      )
      invalid = built(site: site)
      expect(invalid).not_to be_valid
      expect(invalid.error_codes).to include("invalid_routing_policy")
      expect(invalid.routes.first.path)
        .to eq("/docs/clause/clause-1.html")
    end

    it "reports an unresolved explicit start route" do
      invalid = built(site: site_settings(start_route: "missing.html"))
      expect(invalid).not_to be_valid
      expect(invalid.error_codes).to include("unresolved_start_route")
      expect(invalid.metadata.start_route)
        .to eq("/docs/clause/clause-1.html")
    end

    it "accepts index.html as the start route via the site index" do
      indexed = built(site: site_settings(start_route: "index.html"))
      expect(indexed).to be_valid
      expect(indexed.error_codes).not_to include(
        "unresolved_start_route", "unresolved_profile_start_route"
      )
      expect(indexed.metadata.start_route)
        .to eq("/docs/clause/clause-1.html")
    end

    it "reports redirect loops, duplicate sources and unresolved targets" do
      looped = built(site: site_settings(redirects: [
                                           redirect("a.html", "b.html"),
                                           redirect("b.html", "a.html"),
                                         ]))
      expect(looped).not_to be_valid
      expect(looped.error_codes).to include("redirect_loop")

      duplicated = built(site: site_settings(redirects: [
                                               redirect("old.html", "clause/clause-1.html"),
                                               redirect("old.html", "clause/clause-2.html", status: 302),
                                             ]))
      expect(duplicated.error_codes).to include("duplicate_redirect")

      unknown = built(site: site_settings(redirects: [
                                            redirect("old.html", "missing.html"),
                                          ]))
      expect(unknown).not_to be_valid
      expect(unknown.error_codes).to include("unresolved_redirect_target")

      colliding = built(site: site_settings(redirects: [
                                              redirect("clause/clause-1.html", "clause/clause-2.html"),
                                            ]))
      expect(colliding).not_to be_valid
      expect(colliding.error_codes).to include("redirect_route_collision")
    end

    it "reports invalid assets and accepts valid asset references" do
      valid_asset = Metanorma::Document::SiteBundle::AssetRef.new(
        path: "assets/site.css", kind: "stylesheet",
        media_type: "text/css", checksum: "sha256:abc", size: 10
      )
      invalid_asset = Metanorma::Document::SiteBundle::AssetRef.new(
        path: "../escape.css", kind: "stylesheet",
      )
      with_assets = built(assets: [valid_asset, invalid_asset])
      expect(with_assets).not_to be_valid
      expect(with_assets.error_codes).to include("invalid_asset_path")
      expect(with_assets.assets.map(&:path)).to eq(["assets/site.css"])
    end
  end

  describe "profiles and theme references" do
    it "maps a profile reference to theme and profile refs" do
      theme_profile = collection::ProfileReference.new(
        name: "pdfa", kind: "theme", version: "1.0.0",
        options: { "checksum" => "sha256:abc" }
      )
      site_profile = collection::ProfileReference.new(
        name: "pdfa-site", kind: "profile", version: "1.0.0",
      )
      built = build_site_model(
        profile: theme_profile,
        profiles: [site_profile],
      )
      expect(built.theme.name).to eq("pdfa")
      expect(built.theme.kind).to eq("theme")
      expect(built.theme.version).to eq("1.0.0")
      expect(built.theme.checksum).to eq("sha256:abc")
      expect(built.profiles.map(&:name)).to eq(["pdfa-site"])
      expect(built.profiles.first.kind).to eq("profile")
    end
  end

  describe "serialization and compatibility" do
    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "round-trips the site model through JSON" do
      json = model.to_json
      parsed = described_class.from_json(json)

      expect(parsed.routes.map(&:path)).to eq(model.routes.map(&:path))
      expect(parsed.routes.map(&:file_path))
        .to eq(model.routes.map(&:file_path))
      expect(parsed.view_entries.map(&:id))
        .to eq(model.view_entries.map(&:id))
      expect(parsed.view_entries.first.links.map(&:route))
        .to eq(model.view_entries.first.links.map(&:route))
      expect(parsed.metadata.title).to eq(model.metadata.title)
      expect(parsed.metadata.start_route).to eq(model.metadata.start_route)
      expect(parsed.navigation.map(&:id)).to eq(model.navigation.map(&:id))
      expect(parsed.search.documents.map(&:id))
        .to eq(model.search.documents.map(&:id))
      expect(parsed.sitemap.entries.map(&:url))
        .to eq(model.sitemap.entries.map(&:url))
      expect(parsed.structured_data.to_json)
        .to eq(model.structured_data.to_json)
      expect(parsed.not_found.route).to eq(model.not_found.route)
      expect(parsed.redirects.map(&:from)).to eq(model.redirects.map(&:from))
      expect(parsed.variants.map(&:name)).to eq(model.variants.map(&:name))
      expect(parsed.to_json).to eq(json)
    end

    it "reports compatibility against runtime schema and contract versions" do
      report = model.compatibility_report
      expect(report).to be_compatible
      expect(report.diagnostics).to be_empty

      incompatible = described_class.from_json(model.to_json)
      incompatible.contract_version = "2.0"
      bad_report = incompatible.compatibility_report
      expect(bad_report).not_to be_compatible
      diagnostic = bad_report.diagnostics.find do |finding|
        finding.field == "contract_version"
      end
      expect(diagnostic.code).to eq("contract_version_incompatible")

      invalid_schema = described_class.from_json(model.to_json)
      invalid_schema.schema_version = "v1"
      schema_report = invalid_schema.compatibility_report
      expect(schema_report).not_to be_compatible
      expect(schema_report.diagnostics.first.code)
        .to eq("schema_version_invalid")
    end

    it "has no consistency diagnostics for a built model" do
      expect(model.consistency_diagnostics).to be_empty
      expect(model).to be_valid
    end
  end
end
