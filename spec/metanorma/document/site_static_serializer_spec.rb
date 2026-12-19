# frozen_string_literal: true

require_relative "../../support/site_model_spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe Metanorma::Document::SiteModel::StaticSerializer do
  let(:collection) { Metanorma::Document::Collection }
  let(:model) { build_site_model }
  let(:serializer) { described_class.new(model) }
  let(:result) { serializer.emit }

  def embedded_attribute(html, name)
    html.scan(/#{Regexp.escape(name)}="([^"]*)"/).flatten
  end

  def hrefs(html)
    html.scan(/href="([^"]*)"/).flatten
  end

  it "declares the site-static artifact kind" do
    expect(described_class::KIND).to eq("site-static")
  end

  describe "one HTML file per route" do
    it "emits route files at the layout file paths plus shared artifacts" do
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      expect(result.paths).to eq(
        %w[clause/clause-1.html clause/clause-2.html clause/clause-3.html
           assets/site.css sitemap.xml robots.txt asset-manifest.json
           404.html index.html],
      )
      expect(result.html_files.map(&:path)).to eq(
        %w[clause/clause-1.html clause/clause-2.html clause/clause-3.html
           404.html index.html],
      )
    end

    it "emits a root index redirect to the start route" do
      index = result.file("index.html").content
      aggregate_failures do
        expect(index).to include('http-equiv="refresh"')
        expect(index).to include("url=clause/clause-1.html")
        expect(index).to include('href="clause/clause-1.html"')
      end
    end

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "renders entry content, context, links and shared navigation" do
      html = result.file("clause/clause-1.html").content

      expect(html).to include("<!DOCTYPE html>")
      expect(html).to include('<html lang="en" dir="ltr">')
      expect(html).to include("<title>Purpose — PDFA Site</title>")
      expect(html).to include(
        '<meta name="description" content="The purpose of the demo.">',
      )
      expect(html).to include(
        '<link rel="canonical" ' \
        'href="https://example.org/docs/clause/clause-1.html">',
      )
      expect(html).to include(
        '<link rel="stylesheet" href="/docs/assets/site.css">',
      )
      expect(html).to include('type="application/ld+json"')
      expect(html).to include('"@context":"https://schema.org"')
      expect(html).to include('class="skip-link" href="#main-content"')
      expect(html).to include('id="main-content"')
      expect(html).to include('aria-label="Breadcrumb"')
      expect(html).to include('data-entry-id="clause-1"')
      expect(html).to include('data-entry-kind="clause"')
      expect(html).to include('data-entry-route="/docs/clause/clause-1.html"')
      expect(html).to include('id="clause-1"')
      expect(html).to include('<span class="entry-numbering">1.1.1.1</span>')
      expect(html).to include("Purpose")
      expect(html).to include('<p class="entry-description">' \
                              "The purpose of the demo.</p>")

      expect(html).to include(
        '<a href="/docs/clause/clause-2.html" ' \
        'data-link-type="xref" data-link-target="clause-2">Terms</a>',
      )

      expect(html).to include('data-nav-id="clauses"')
      expect(html).to include('aria-current="page"')
      expect(html).to include('rel="next"')
      expect(html).to include(
        '<a rel="next" href="/docs/clause/clause-2.html">Terms</a>',
      )
      expect(html).to include(
        '<a class="site-name" href="/docs/clause/clause-1.html">PDFA Site</a>',
      )
    end

    it "links every routed target to a known route path" do
      known_paths = model.routes.map(&:path) + ["/docs/assets/site.css"]
      model.routes.each do |route|
        html = result.file(route.file_path).content
        internal = hrefs(html).select do |href|
          href.start_with?("/docs/")
        end
        expect(internal - known_paths).to be_empty, route.path
        expect(internal).to include(route.path)
      end
    end

    it "renders breadcrumbs from ancestor context and prev/next navigation" do
      html = result.file("clause/clause-2.html").content
      expect(html).to include('aria-label="Breadcrumb"')
      expect(html).to include("<span>Demo Publication</span>")
      expect(html).to include("<span>Scope</span>")
      expect(html).to include(
        '<li><span aria-current="page">Terms</span></li>',
      )
      expect(html).to include(
        '<a rel="prev" href="/docs/clause/clause-1.html">Purpose</a>',
      )
      expect(html).to include(
        '<a rel="next" href="/docs/clause/clause-3.html">' \
        "Cited documents</a>",
      )
    end

    it "shares the same navigation links across every page" do
      pages = model.routes.map { |route| result.file(route.file_path).content }
      expect(pages).to all(include(
                             'href="/docs/clause/clause-1.html"',
                             'href="/docs/clause/clause-2.html"',
                             'href="/docs/clause/clause-3.html"',
                           ))
      current = result.file("clause/clause-2.html").content
      expect(current).to include(
        '<a class="nav-link" href="/docs/clause/clause-2.html" ' \
        'aria-current="page">',
      )
      expect(current).to include(
        '<span class="nav-link-text">Terms</span>',
      )
      expect(current).not_to include(
        '<a class="nav-link" href="/docs/clause/clause-1.html" ' \
        'aria-current="page">',
      )
    end

    it "renders a grouped layout as one page with multiple entries" do
      grouped = build_site_model(
        view: site_clause_view,
        layout: site_layout(name: "grouped", strategy: "grouped",
                            group_by: "parent",
                            path_template: "sections/{group}/index.html"),
        site: site_settings(start_route: nil, redirects: []),
      )
      grouped_result = described_class.new(grouped).emit

      expect(grouped_result).to be_valid
      expect(grouped_result.paths).to include(
        "sections/section-1/index.html", "sections/section-2/index.html"
      )
      expect(grouped_result.paths).not_to include(
        "clause/clause-1.html", "clause/clause-2.html"
      )
      page = grouped_result.file("sections/section-1/index.html").content
      expect(embedded_attribute(page, "data-entry-id"))
        .to eq(%w[clause-1 clause-2])
      expect(page).to include("<h1")
      expect(page).to include("<h2")
      expect(page).to include("Purpose")
      expect(page).to include("Terms")
    end
  end

  describe "html extension style and layout paths" do
    it "uses indexified file paths and directory routes" do
      indexified = build_site_model(
        site: site_settings(
          start_route: "clause/clause-1.html",
          redirects: [],
          routing_policy: collection::RoutingPolicy.new(
            html_extension_style: "indexify", trailing_slash: true,
          ),
        ),
      )
      built = described_class.new(indexified).emit
      expect(built).to be_valid
      expect(built.paths).to include(
        "clause/clause-1/index.html",
        "clause/clause-2/index.html",
        "clause/clause-3/index.html",
      )
      html = built.file("clause/clause-1/index.html").content
      expect(html).to include(
        '<link rel="canonical" ' \
        'href="https://example.org/docs/clause/clause-1/">',
      )
      expect(html).to include('href="/docs/clause/clause-2/"')
    end

    it "uses extensionless file paths for html_extension_style drop" do
      dropped = build_site_model(
        site: site_settings(
          start_route: "clause/clause-1.html",
          redirects: [],
          routing_policy: collection::RoutingPolicy.new(
            html_extension_style: "drop",
          ),
        ),
      )
      built = described_class.new(dropped).emit
      expect(built).to be_valid
      expect(built.paths).to include(
        "clause/clause-1", "clause/clause-2", "clause/clause-3"
      )
      expect(built.paths).not_to include("clause/clause-1.html")
      expect(built.file("clause/clause-1").content)
        .to include('href="/docs/clause/clause-2"')
    end
  end

  describe "auxiliary artifacts and assets" do
    it "emits shared stylesheet, not-found page, sitemap and robots" do
      css = result.file("assets/site.css").content
      expect(css).to include(".site-layout")
      model.routes.each do |route|
        expect(result.file(route.file_path).content)
          .to include('href="/docs/assets/site.css"')
      end

      not_found = result.file("404.html").content
      expect(not_found).to include("<title>Not found</title>")
      expect(not_found).to include(
        'href="/docs/clause/clause-1.html"',
      )

      sitemap = result.file("sitemap.xml").content
      expect(sitemap).to include(
        "<loc>https://example.org/docs/clause/clause-1.html</loc>",
      )
      expect(result.file("robots.txt").content)
        .to include("Sitemap: https://example.org/docs/sitemap.xml")
    end

    it "emits supplied asset files and lists them in the manifest" do
      with_assets = described_class.new(
        model, asset_files: { "assets/logo.svg" => "<svg></svg>\n" }
      ).emit
      expect(with_assets).to be_valid
      expect(with_assets.file("assets/logo.svg").content)
        .to eq("<svg></svg>\n")
      manifest = JSON.parse(with_assets.file("asset-manifest.json").content)
      paths = manifest["assets"].map { |asset| asset["path"] }
      expect(paths).to include("assets/site.css", "assets/logo.svg")
      css_ref = manifest["assets"].find do |asset|
        asset["path"] == "assets/site.css"
      end
      expect(css_ref["kind"]).to eq("stylesheet")
    end
  end

  describe "SPA and static parity" do
    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "emits the same routes, entries, content and links from one SiteModel" do
      spa_result = Metanorma::Document::SiteModel::SpaSerializer
        .new(model).emit
      static_result = described_class.new(model).emit

      expect(spa_result).to be_valid
      expect(static_result).to be_valid

      # One route table drives both targets.
      expect(spa_result.bundle.routes.map(&:path))
        .to eq(model.routes.map(&:path))
      expect(spa_result.bundle.routes.map(&:path))
        .to eq(model.routes.map(&:path))
      expect(static_result.files.select do |file|
        file.media_type.start_with?("text/html") &&
          !file.path.end_with?("404.html", "index.html")
      end.map(&:path)).to eq(model.routes.map(&:file_path))

      model.routes.each do |route|
        chunk = Metanorma::Document::SiteModel::RouteChunk.from_json(
          spa_result.file(route.data_chunk).content,
        )
        page = static_result.file(route.file_path).content
        chunk_ids = chunk.entries.map(&:id)
        static_ids = embedded_attribute(page, "data-entry-id")

        expect(static_ids).to eq(chunk_ids)
        expect(static_ids).to eq(route.entry_ids)

        chunk.entries.each do |entry|
          expect(page).to include(entry.title)
          expect(page).to include(entry.route)
          expect(page).to include("data-entry-kind=\"#{entry.node_type}\"")
        end

        chunk.entries.flat_map(&:links).each do |link|
          next if link.route.nil?

          expect(page).to include("href=\"#{link.route}\"")
          expect(page).to include("data-link-target=\"#{link.target}\"")
        end
      end

      # Navigation routes are shared by bundle and static pages.
      nav_routes = model.navigation.flat_map do |tree|
        tree.entries.flat_map do |entry|
          flatten_navigation(entry)
        end
      end.compact.uniq
      nav_routes.each do |nav_route|
        expect(spa_result.bundle.routes.map(&:path)).to include(nav_route)
        page = static_result.files.find do |file|
          file.path == model.route_by_path(nav_route).file_path
        end
        expect(page.content).to include("href=\"#{nav_route}\"")
      end
    end

    it "supports different views and layouts for different outputs" do
      sections = build_site_model(
        view: site_section_view,
        layout: site_layout(name: "section-pages"),
        site: site_settings(start_route: nil, redirects: []),
      )
      sections_spa = Metanorma::Document::SiteModel::SpaSerializer
        .new(sections).emit
      sections_static = described_class.new(sections).emit

      expect(sections_spa).to be_valid
      expect(sections_static).to be_valid
      expect(sections_spa.bundle.routes.map(&:path)).to eq(
        %w[/docs/section/section-1.html /docs/section/section-2.html],
      )
      expect(sections_static.paths).to include(
        "section/section-1.html", "section/section-2.html"
      )
      expect(sections_static.file("section/section-1.html").content)
        .to include("Scope")
    end
  end

  describe "contract version compatibility and writing" do
    it "rejects an incompatible contract version without partial output" do
      incompatible = Metanorma::Document::SiteModel.from_json(model.to_json)
      incompatible.contract_version = "2.0"
      bad = described_class.new(incompatible).emit

      expect(bad).not_to be_valid
      expect(bad.files).to be_empty
      expect(bad.error_codes).to include("contract_version_incompatible")
    end

    it "writes static files below the consumer destination" do
      Dir.mktmpdir("static-out") do |dir|
        written = serializer.write(dir)
        expect(written).to be_valid
        expect(File.file?(File.join(dir, "clause/clause-1.html")))
          .to be(true)
        expect(File.read(File.join(dir, "sitemap.xml")))
          .to eq(written.file("sitemap.xml").content)
        expect(File.file?(File.join(dir, "assets/site.css"))).to be(true)
      end
    end
  end

  describe "rich table of contents" do
    let(:nav_model) do
      nodes = [
        collection_node("part-docs", "part", "PDF Association Documents"),
        collection_node(
          "doc-an-1", "document", "Application Note 001",
          variant: collection_variant(edition: "1", locale: "en"),
          metadata: {
            "docidentifier" => "PDFa AN 001:2018 (1.0.0)",
            "doctype" => "application-note",
            "status" => "published",
            "edition" => "1",
            "revdate" => "2018-09-17",
          }
        ),
        collection_node(
          "doc-bpg-1", "document", "Best Practice Guide 001",
          variant: collection_variant(edition: "1.1", locale: "en"),
          metadata: {
            "docidentifier" => "PDFa BPG 001:2023 (1.1.0)",
            "doctype" => "best-practice-guide",
            "status" => "published",
            "edition" => "1.1",
            "revdate" => "2023-07-06",
          }
        ),
        collection_node(
          "doc-spec-1", "document", "PDF Reference",
          variant: collection_variant(edition: "1.0", locale: "en"),
          metadata: {
            "docidentifier" => "PDF-REF",
            "doctype" => "specification",
            "status" => "draft",
            "edition" => "1.0",
          }
        ),
        collection_node(
          "sec-1", "section", "Scope",
          variant: collection_variant(edition: "1.0", locale: "en")
        ),
      ]
      relations = [
        collection_relation("contains", "part-docs", "doc-an-1", order: 1),
        collection_relation("contains", "part-docs", "doc-bpg-1", order: 2),
        collection_relation("contains", "part-docs", "doc-spec-1", order: 3),
        collection_relation("contains", "doc-spec-1", "sec-1", order: 1),
      ]
      view = collection::View.new(
        name: "pages",
        query: collection::NodeQuery.new(
          ids: %w[part-docs doc-an-1 doc-bpg-1 doc-spec-1 sec-1],
        ),
      )
      build_site_model(
        graph: collection::Graph.new(nodes: nodes, relations: relations),
        view: view,
        layout: site_layout,
        site: site_settings(start_route: "part/part-docs.html",
                            redirects: []),
      )
    end

    let(:nav_result) { described_class.new(nav_model).emit }

    def page_for(entry_id)
      route = nav_model.routes.find do |item|
        item.entry_ids.include?(entry_id)
      end
      nav_result.file(route.file_path).content
    end

    # rubocop:disable-next RSpec/ExampleLength
    it "renders counts, filter, group headings and document metadata" do
      page = page_for("part-docs")
      aggregate_failures do
        expect(page).to include('class="site-toc"')
        expect(page).to include("data-toc-filter")
        expect(page).to include('aria-label="Filter contents"')
        expect(page).to include("data-toc-count")
        expect(page).to include("5 pages")
        expect(page).to include('data-toc-search="')
        expect(page).to include(
          '<li class="nav-group-label" data-doctype="application-note">',
        )
        expect(page).to include("Application Notes")
        expect(page).to include("Best Practice Guides")
        expect(page).to include("Specifications")
        expect(page).to include(
          'data-kind="document" data-doctype="application-note"',
        )
        expect(page).to include(
          '<span class="nav-badge" aria-hidden="true">AN</span>',
        )
        expect(page).to include(
          '<span class="nav-meta-code">AN 001:2018</span>',
        )
        expect(page).to include(
          '<span class="nav-meta-version">v1.0.0</span>',
        )
        expect(page).to include(
          '<span class="nav-status" data-status="published">Published</span>',
        )
        expect(page).to include(
          '<span class="nav-status" data-status="draft">Draft</span>',
        )
        expect(page).to include(
          '<span class="nav-meta-code">PDF-REF</span>',
        )
        expect(page).to include("data-toc-filter")
        expect(page).to include("[data-toc-filter]")
      end
    end

    it "collapses nested branches unless they are on the active trail" do
      part_page = page_for("part-docs")
      expect(part_page.scan('<details class="nav-branch" open>').length)
        .to eq(1)
      expect(part_page).to include('<details class="nav-branch">')

      section_page = page_for("sec-1")
      expect(section_page.scan('<details class="nav-branch" open>').length)
        .to eq(2)
      expect(section_page).to include(
        '<a class="nav-link" href="/docs/section/sec-1.html" ' \
        'aria-current="page">',
      )
      expect(section_page).to include('class="nav-item is-active-trail')
    end

    it "keeps the rich navigation in the SPA bundle" do
      bundle = Metanorma::Document::SiteModel::SpaSerializer
        .new(nav_model).emit.bundle
      entry = bundle.navigation.first.entries.first
      expect(entry.title).to eq("PDF Association Documents")
      document = entry.children.first
      expect(document.doctype).to eq("application-note")
      expect(document.identifier).to eq("PDFa AN 001:2018 (1.0.0)")
      expect(document.status).to eq("published")
      expect(document.date).to eq("2018-09-17")
    end
  end

  def flatten_navigation(entry)
    [entry.route, *entry.children.flat_map do |child|
      flatten_navigation(child)
    end]
  end
end
