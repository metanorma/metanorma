# frozen_string_literal: true

# rubocop:disable RSpec/MultipleMemoizedHelpers

require_relative "../../support/site_model_spec_helper"
require "metanorma/standoc"
require "nokogiri"
require "fileutils"
require "tmpdir"

RSpec.describe "SiteModel HTML content rendering and SPA runtime" do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model_class) { Metanorma::Document::SiteModel }
  let(:static_serializer_class) do
    Metanorma::Document::SiteModel::StaticSerializer
  end
  let(:spa_serializer_class) { Metanorma::Document::SiteModel::SpaSerializer }
  let(:fixture_dir) { File.expand_path("../../fixtures/site", __dir__) }
  let(:fixture_path) do
    File.join(fixture_dir, "lantern-atlas.presentation.xml")
  end
  let(:document_root) do
    Metanorma::Standoc::Document::Root.from_xml(File.read(fixture_path))
  end
  let(:asset_path) do
    "assets/content/lantern-atlas/images/frame-sketch.svg"
  end
  let(:asset_content) do
    File.read(File.join(fixture_dir, "images/frame-sketch.svg"))
  end
  let(:model) { build_atlas_model }
  let(:asset_files) { { asset_path => asset_content } }

  def payload_node(id, title, ref)
    collection_node(
      id, "clause", title,
      payload: collection::PayloadReference.new(
        family: "metanorma-document", ref: ref,
      ),
      variant: collection_variant(edition: "1", locale: "en")
    )
  end

  def atlas_graph(nodes: nil)
    nodes ||= [
      collection_node("pub", "publication", "Atlas guide"),
      payload_node("overview", "Overview", "lantern-atlas#overview"),
      payload_node("details", "Details", "lantern-atlas#details"),
    ]
    relations = [
      collection_relation("contains", "pub", "overview", order: 1,
                                                         role: "body"),
      collection_relation("contains", "pub", "details", order: 2,
                                                        role: "body"),
    ]
    collection::Graph.new(nodes: nodes, relations: relations)
  end

  def atlas_view(name: "clauses", ids: nil)
    query = if ids
              collection::NodeQuery.new(ids: ids)
            else
              collection::NodeQuery.new(kind: "clause")
            end
    collection::View.new(name: name, query: query)
  end

  def atlas_layout(strategy: "one-entry-per-route",
                   path_template: "clause/{slug}.html", group_by: nil)
    collection::OutputLayout.new(
      name: "pages", strategy: strategy, path_template: path_template,
      group_by: group_by
    )
  end

  def atlas_site(**overrides)
    defaults = {
      base_url: "https://example.org/docs",
      base_path: "/docs",
      start_route: "clause/overview.html",
      metadata: {
        "title" => "Atlas Site",
        "description" => "Atlas documents",
        "keywords" => %w[atlas lantern],
      },
      redirects: [],
    }
    collection::SiteSettings.new(**defaults, **overrides)
  end

  def build_atlas_model(graph: atlas_graph, view: atlas_view,
                        layout: atlas_layout, site: atlas_site,
                        payloads: { "lantern-atlas" => document_root },
                        payload_roots: { "lantern-atlas" => fixture_dir },
                        payload_documents: nil)
    site_model_class.build(
      graph: graph,
      view: view,
      layout: layout,
      site: site,
      payloads: payloads,
      payload_roots: payload_roots,
      payload_documents: payload_documents || {},
    )
  end

  def static_result_for(site_model, files: asset_files)
    static_serializer_class.new(site_model, asset_files: files).emit
  end

  def spa_result_for(site_model, files: asset_files, frontend_dist: nil)
    spa_serializer_class.new(
      site_model, asset_files: files, frontend_dist: frontend_dist
    ).emit
  end

  def page_html(result, path)
    Nokogiri::HTML(result.file(path).content)
  end

  describe "real document content rendered by the HTML engine" do
    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "renders headings, paragraphs, notes, figures, tables and images" do
      expect(model).to be_valid
      expect(model.error_codes).to be_empty
      entry = model.entry("overview")

      expect(entry.payload.family).to eq("metanorma-document")
      expect(entry.payload.ref).to eq("lantern-atlas#overview")
      expect(entry.content.media_type).to eq("text/html")
      expect(entry.content.source_ref).to eq("lantern-atlas#overview")

      html = entry.content.html
      expect(html).to include("<h1>1 Overview</h1>")
      expect(html).to include(
        "Atlas instructions are <strong>bold</strong> and " \
        "<em>emphasized</em>",
      )
      expect(html).to include('href="https://example.test/atlas"')
      expect(html).to include('id="atlas-note" class="note-block"')
      expect(html).to include("Remember the atlas rule.")
      expect(html).to include('id="atlas-figure" class="figure"')
      expect(html).to include("<figcaption>Figure 1 — Atlas figure</figcaption>")
      expect(html).to include(
        '<img src="/docs/assets/content/lantern-atlas/images/' \
        'frame-sketch.svg" alt="Square ring with a handle" loading="lazy" />',
      )
      expect(html).to include('id="atlas-table" class="table-block"')
      expect(html).to include("<td><p>Rail</p></td>")
      expect(entry.content.text).to include("Atlas instructions")
    end

    it "renders sourcecode, math, footnotes and resolved cross-page links" do
      html = model.entry("details").content.html

      expect(html).to include("<h1>2 Details</h1>")
      expect(html).to include(
        '<a href="/docs/clause/overview.html#overview">',
      )
      expect(html).to include(
        '<a href="/docs/clause/overview.html#atlas-table">',
      )
      expect(html).to include(
        'id="atlas-code" class="sourcecode"',
      )
      listing = Nokogiri::HTML(html).at_css("#atlas-code code")
      expect(listing.text).to eq('puts "atlas"')
      expect(html).to include('id="atlas-formula" class="formula"')
      expect(html).to include("<math")
      expect(html).to include("<mo>+</mo>")
      expect(html).to include('class="fn-marker"')
      expect(html).to include('class="footnotes-section"')
      expect(html).to include("Atlas footnote text.")
    end

    it "attaches content asset references discovered from payload roots" do
      expect(model.assets.map(&:path)).to eq([asset_path])
      asset = model.assets.first
      expect(asset.kind).to eq("image")
      expect(asset.media_type).to eq("image/svg+xml")
      expect(asset.size).to eq(asset_content.bytesize)
      expect(asset.checksum).to eq(
        Metanorma::Document::SiteModel::RenderHelpers.checksum(asset_content),
      )
    end

    it "externalizes embedded data URI images into deterministic assets" do
      png = "\x89PNG\r\n\x1A\n".b + ("x".b * 16)
      xml = File.read(fixture_path).sub(
        'src="images/frame-sketch.svg"',
        %(src="data:image/png;base64,#{Base64.strict_encode64(png)}"),
      )
      root = Metanorma::Standoc::Document::Root.from_xml(xml)
      embedded = build_atlas_model(payloads: { "lantern-atlas" => root })
      expect(embedded).to be_valid

      html = embedded.entry("overview").content.html
      expect(html).not_to include("data:image/png;base64,")
      expect(html).to match(
        %r{src="/docs/assets/content/lantern-atlas/images/embedded-[0-9a-f]{16}\.png"},
      )
      embedded_pattern =
        %r{assets/content/lantern-atlas/images/embedded-[0-9a-f]{16}\.png}
      embedded_path = html[embedded_pattern]
      expect(embedded.embedded_files[embedded_path]).to eq(png)
      expect(embedded.assets.map(&:path)).to include(embedded_path)

      files = asset_files.merge(embedded.embedded_files)
      static = static_result_for(embedded, files: files)
      expect(static.file(embedded_path).content).to eq(png)
    end

    it "reports unresolved content links as diagnostics" do
      only_details = build_atlas_model(
        view: atlas_view(ids: ["details"]),
        site: atlas_site(start_route: nil),
      )

      expect(only_details).not_to be_valid
      expect(only_details.error_codes).to include("unresolved_internal_link")
      diagnostic = only_details.errors.find do |finding|
        finding.code == "unresolved_internal_link"
      end
      expect(diagnostic.details["from"]).to eq("details")
      expect(diagnostic.subject).to eq("overview")
    end

    it "reports unresolved payloads and missing payload assets" do
      ghost = payload_node("ghost", "Ghost", "lantern-atlas#missing")
      missing_ref = build_atlas_model(
        graph: atlas_graph(nodes: [ghost]),
        view: atlas_view(ids: ["ghost"]),
        site: atlas_site(start_route: nil),
      )
      expect(missing_ref).not_to be_valid
      expect(missing_ref.error_codes).to include("unresolved_payload")

      Dir.mktmpdir("atlas-empty") do |empty|
        missing_asset = build_atlas_model(
          payload_roots: { "lantern-atlas" => empty },
        )
        expect(missing_asset).not_to be_valid
        expect(missing_asset.error_codes).to include("missing_payload_asset")
        diagnostic = missing_asset.errors.find do |finding|
          finding.code == "missing_payload_asset"
        end
        expect(diagnostic.subject).to eq("images/frame-sketch.svg")
      end
    end

    it "binds payloads by document root, direct model and reports misses" do
      by_documents = build_atlas_model(
        payloads: {},
        payload_documents: { "lantern-atlas" => document_root },
      )
      expect(by_documents).to be_valid
      expect(by_documents.entry("overview").content.html)
        .to include("1 Overview")

      section = document_root.sections.clause.first
      direct = build_atlas_model(
        payloads: { "overview" => section },
        view: atlas_view(ids: ["overview"]),
        site: atlas_site(start_route: nil),
      )
      expect(direct).to be_valid
      expect(direct.entry("overview").content.html).to include("1 Overview")

      no_sources = site_model_class.build(
        graph: atlas_graph,
        view: atlas_view,
        layout: atlas_layout,
        site: atlas_site(start_route: nil),
      )
      expect(no_sources.error_codes).to include("unresolved_payload")
    end

    it "does not duplicate or slice content in a grouped layout" do
      grouped = build_atlas_model(
        layout: atlas_layout(
          strategy: "grouped", group_by: "parent",
          path_template: "sections/{group}/index.html"
        ),
        site: atlas_site(start_route: nil),
      )
      expect(grouped).to be_valid
      expect(grouped.routes.length).to eq(1)
      route = grouped.routes.first
      expect(route.entry_ids).to eq(%w[overview details])

      page = static_result_for(grouped).file(route.file_path).content
      page_doc = Nokogiri::HTML(page)
      expect(page_doc.text.scan("Atlas instructions").size).to eq(1)
      expect(page_doc.at_css("#atlas-code code").text).to eq('puts "atlas"')
      expect(grouped.view_entries.map { |entry| entry.content.html }.none?)
        .to be(false)
    end

    it "skips aggregate entry content when skip_aggregate_content is set" do
      aggregate_graph = atlas_graph(
        nodes: [
          payload_node("pub", "Atlas guide", "lantern-atlas"),
          payload_node("overview", "Overview", "lantern-atlas#overview"),
          payload_node("details", "Details", "lantern-atlas#details"),
        ],
      )
      view = atlas_view(ids: %w[pub overview details])

      full = build_atlas_model(
        graph: aggregate_graph, view: view,
        site: atlas_site(start_route: nil)
      )
      expect(full.entry("pub").content.html).to include("Atlas instructions")

      hub = site_model_class.build(
        graph: aggregate_graph, view: view,
        layout: atlas_layout,
        site: atlas_site(start_route: nil),
        payloads: { "lantern-atlas" => document_root },
        payload_roots: { "lantern-atlas" => fixture_dir },
        skip_aggregate_content: true
      )
      expect(hub).to be_valid
      expect(hub.entry("pub").content).to be_nil
      expect(hub.entry("overview").content.html).to include("1 Overview")
      expect(hub.entry("details").content.html).to include("2 Details")
    end
  end

  describe "site-static rendering with the HTML components" do
    let(:result) { static_result_for(model) }

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "renders route pages with real content and shared site chrome" do
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      expect(result.paths).to include(
        "clause/overview.html", "clause/details.html", asset_path
      )

      page = page_html(result, "clause/overview.html")
      expect(page.at_css("main#main-content")).not_to be_nil
      expect(page.at_css("a.skip-link")["href"]).to eq("#main-content")
      expect(page.at_css("nav.site-nav")).not_to be_nil
      expect(page.at_css("nav.site-nav a[aria-current='page']")["href"])
        .to eq("/docs/clause/overview.html")
      expect(page.at_css("nav.breadcrumb")).not_to be_nil
      expect(page.at_css("link[rel='canonical']")["href"])
        .to eq("https://example.org/docs/clause/overview.html")
      expect(page.css("script[type='application/ld+json']")).not_to be_empty
      expect(page.at_css("meta[name='keywords']")["content"])
        .to eq("atlas, lantern")

      content = page.at_css("div[data-entry-content='html']")
      expect(content.at_css("h1").text).to eq("1 Overview")
      expect(page.at_css("article.site-entry > .entry-title")).to be_nil
      expect(content.at_css("strong").text).to eq("bold")
      expect(content.at_css("table#atlas-table")).not_to be_nil
      expect(content.at_css("figure#atlas-figure")).not_to be_nil
      expect(content.at_css("div#atlas-note")).not_to be_nil
      expect(content.at_css("img")["src"]).to eq("/docs/#{asset_path}")

      details = page_html(result, "clause/details.html")
      details_content = details.at_css("div[data-entry-content='html']")
      expect(details_content.at_css("figure#atlas-code")).not_to be_nil
      expect(details_content.at_css("div#atlas-formula")).not_to be_nil
      expect(details_content.at_css("math")).not_to be_nil
      expect(details_content.at_css("section.footnotes-section")).not_to be_nil
      expect(details_content.at_css("a[href='/docs/clause/overview.html#overview']"))
        .not_to be_nil
    end

    it "emits referenced content assets and lists them in the manifest" do
      expect(result.file(asset_path).content).to eq(asset_content)
      manifest = JSON.parse(result.file("asset-manifest.json").content)
      asset = manifest["assets"].find { |item| item["path"] == asset_path }
      expect(asset["kind"]).to eq("image")
      expect(asset["checksum"]).to eq(
        Metanorma::Document::SiteModel::RenderHelpers.checksum(asset_content),
      )
      expect(result.file("assets/site.css").content)
        .to include(".site-layout")
    end

    it "links every internal reference to an emitted route and anchor" do
      route_paths = model.routes.map(&:path)
      model.routes.each do |route|
        page = page_html(result, route.file_path)
        page.css("a[href]").each do |link|
          href = link["href"]
          next unless href.start_with?("/docs/")

          path, fragment = href.split("#", 2)
          expect(route_paths).to include(path)
          next if fragment.nil?

          target_file = model.route_by_path(path).file_path
          target_doc = page_html(result, target_file)
          expect(target_doc.at_css("[id='#{fragment}']")).not_to be_nil,
                                                                 href
        end
      end
    end

    it "reports model assets that were not supplied as asset files" do
      missing = static_result_for(model, files: {})
      expect(missing).to be_valid
      diagnostic = missing.diagnostics.find do |finding|
        finding.code == "missing_asset_file"
      end
      expect(diagnostic).not_to be_nil
      expect(diagnostic.subject).to eq(asset_path)
    end
  end

  describe "site-spa bundle, runtime shell and data chunks" do
    let(:empty_dist) { Dir.mktmpdir("spa-dist") }
    let(:result) { spa_result_for(model, frontend_dist: empty_dist) }

    after { FileUtils.remove_entry(empty_dist) }

    # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
    it "emits a deterministic runtime shell, fallback assets and chunks" do
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      expect(result.paths).to include(
        "site-bundle.json", "index.html", "404.html",
        "host-fallback.json", "_redirects", "asset-manifest.json",
        "data/docs-clause-overview-html.json",
        "data/docs-clause-details-html.json",
        "assets/app.iife.js", "assets/app.css", asset_path
      )
      shell = result.file("index.html").content
      expect(shell).to include('data-bundle="/docs/site-bundle.json"')
      expect(shell).to include(
        'data-start-route="/docs/clause/overview.html"',
      )
      expect(shell).to include('data-base-path="/docs"')
      expect(shell).to include('data-fallback="/docs/index.html"')
      expect(shell).to include('data-contract-version="1.0"')
      expect(shell).to include('data-schema-version="1.0"')
      expect(shell).to include('href="/docs/assets/app.css"')
      expect(shell).to include('src="/docs/assets/app.iife.js" defer')
      expect(shell).to include('id="route-announcer"')
      expect(result.file("404.html").content).to eq(shell)

      script = result.file("assets/app.iife.js").content
      expect(script).to include("SUPPORTED_SCHEMA")
      expect(script).to include("fetch(bundleUrl)")
      expect(script).to include("route.data_chunk")
      expect(script).to include("window.history.pushState")
      expect(result.file("assets/app.css").content).to include(".site-entry")
    end

    it "emits deep-link host fallback metadata" do
      fallback = JSON.parse(result.file("host-fallback.json").content)
      expect(fallback["fallback_file"]).to eq("index.html")
      expect(fallback["not_found_file"]).to eq("404.html")
      expect(fallback["start_route"]).to eq("/docs/clause/overview.html")
      expect(fallback["base_path"]).to eq("/docs")
      expect(fallback["rewrites"]).to eq([
                                           {
                                             "from" => "/docs/*",
                                             "to" => "/docs/index.html",
                                             "status" => 200,
                                           },
                                         ])
      expect(result.file("_redirects").content)
        .to include("/docs/* /docs/index.html 200")
    end

    it "serializes route chunks with the same rendered content as static" do
      static = static_result_for(model)
      spa = result

      model.routes.each do |route|
        chunk = Metanorma::Document::SiteModel::RouteChunk.from_json(
          spa.file(route.data_chunk).content,
        )
        expect(chunk.route.path).to eq(route.path)
        expect(chunk.entries.map(&:id)).to eq(route.entry_ids)

        chunk.entries.each do |entry|
          expect(entry.content).not_to be_nil
          expect(entry.content.html).to eq(
            model.entry(entry.id).content.html,
          )
          page = static.file(route.file_path).content
          expect(page).to include(
            '<div class="entry-content" data-entry-content="html">' \
            "#{entry.content.html}</div>",
          )
        end
      end

      manifest = JSON.parse(spa.file("asset-manifest.json").content)
      paths = manifest["assets"].map { |asset| asset["path"] }
      model.routes.each do |route|
        expect(paths).to include(route.data_chunk)
        chunk_asset = manifest["assets"].find do |asset|
          asset["path"] == route.data_chunk
        end
        expect(chunk_asset["kind"]).to eq("data")
        expect(chunk_asset["checksum"]).to eq(
          Metanorma::Document::SiteModel::RenderHelpers.checksum(
            spa.file(route.data_chunk).content,
          ),
        )
      end
    end

    it "uses built frontend assets when a dist directory is supplied" do
      Dir.mktmpdir("spa-built") do |dir|
        File.write(File.join(dir, "app.iife.js"), "console.log('site');\n")
        File.write(File.join(dir, "app.css"), "body { color: black; }\n")
        File.write(File.join(dir, "index.html"), "not copied\n")

        built = spa_result_for(
          model, frontend_dist: dir, files: asset_files
        )
        expect(built).to be_valid
        expect(built.file("assets/app.iife.js").content)
          .to eq("console.log('site');\n")
        expect(built.file("assets/app.css").content)
          .to eq("body { color: black; }\n")
        expect(built.paths).not_to include("assets/index.html")
        ref = built.bundle.assets.find do |asset|
          asset.path == "assets/app.iife.js"
        end
        expect(ref.checksum).to eq(
          Metanorma::Document::SiteModel::RenderHelpers.checksum(
            "console.log('site');\n",
          ),
        )
      end
    end

    it "warns when an explicit frontend dist directory is missing" do
      missing = spa_result_for(
        model, frontend_dist: File.join(fixture_dir, "no-such-dist")
      )
      expect(missing).to be_valid
      expect(missing.diagnostics.map(&:code)).to include("frontend_dist_missing")
      expect(missing.file("assets/app.iife.js")).not_to be_nil
    end

    it "reports model assets that were not supplied as asset files" do
      missing = spa_result_for(model, files: {}, frontend_dist: empty_dist)
      expect(missing).to be_valid
      diagnostic = missing.diagnostics.find do |finding|
        finding.code == "missing_asset_file"
      end
      expect(diagnostic).not_to be_nil
      expect(diagnostic.subject).to eq(asset_path)
      expect(missing.file(asset_path)).to be_nil
    end
  end

  describe "SPA and static parity from one SiteModel" do
    it "emits the same routes, navigation and rendered content" do
      static = static_result_for(model)
      spa = spa_result_for(model, frontend_dist: nil)

      expect(static).to be_valid
      expect(spa).to be_valid
      expect(spa.bundle.routes.map(&:path)).to eq(model.routes.map(&:path))
      # The static host also gets a root index.html redirect, not a route.
      expect(static.files.select do |file|
        file.media_type.start_with?("text/html") &&
          !file.path.end_with?("404.html")
      end.map(&:path)).to eq(model.routes.map(&:file_path) + ["index.html"])

      nav_routes = model.navigation.flat_map do |tree|
        tree.entries.flat_map { |entry| flatten_nav(entry) }
      end.compact.uniq
      nav_routes.each do |nav_route|
        expect(spa.bundle.routes.map(&:path)).to include(nav_route)
        page = static.file(model.route_by_path(nav_route).file_path).content
        expect(page).to include("href=\"#{nav_route}\"")
      end

      model.routes.each do |route|
        chunk = Metanorma::Document::SiteModel::RouteChunk.from_json(
          spa.file(route.data_chunk).content,
        )
        static_html = static.file(route.file_path).content
        chunk.entries.each do |entry|
          expect(static_html).to include(entry.title)
          expect(static_html).to include(entry.content.html)
        end
      end
    end
  end

  def flatten_nav(entry)
    [entry.route, *entry.children.flat_map { |child| flatten_nav(child) }]
  end
end

# rubocop:enable RSpec/MultipleMemoizedHelpers
