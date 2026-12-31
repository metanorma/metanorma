# frozen_string_literal: true

require "spec_helper"

RSpec.describe "SiteModel static redirects and redirect reasons" do
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:bundle) { Metanorma::Document::SiteBundle }
  let(:collection) { Metanorma::Document::Collection }

  def route(path, file_path, title)
    site_model::Route.new(
      path: path, file_path: file_path, title: title, kind: "document",
      entry_ids: [path],
    )
  end

  def model(redirects:, base_path: nil)
    routes = [
      route("/document-4-en.html", "document-4-en.html", "Document 4"),
      route("/document-4-en/clause.html", "document-4-en/clause.html",
            "Clause"),
    ]
    entries = routes.each_with_index.map do |item, index|
      site_model::ViewEntry.new(
        id: "entry-#{index + 1}", route: item.path, title: item.title,
        node_type: "document",
      )
    end
    routes.each_with_index do |item, index|
      item.entry_ids = ["entry-#{index + 1}"]
    end
    site_model.new(
      schema_version: site_model::SCHEMA_VERSION,
      contract_version: site_model::CONTRACT_VERSION,
      metadata: site_model::Metadata.new(
        title: "Demo", language: "en", direction: "ltr",
        base_path: base_path,
      ),
      routes: routes,
      view_entries: entries,
      redirects: redirects,
    )
  end

  def redirect(from:, to:, reason: "alias")
    bundle::Redirect.new(from: from, to: to, status: 301, reason: reason)
  end

  it "emits meta-refresh redirect stubs for SiteModel redirects" do
    redirects = [
      redirect(from: "/document-4-en/first-section.html",
               to: "/document-4-en/clause.html"),
      redirect(from: "/legacy.html", to: "/document-4-en.html"),
      redirect(from: "/old/", to: "/document-4-en.html"),
      redirect(from: "/configured.html", to: "/document-4-en.html",
               reason: "configured"),
    ]
    result = site_model::StaticSerializer.new(model(redirects: redirects)).emit
    expect(result).to be_valid
    files = result.files.to_h { |file| [file.path, file.content] }

    nested = files["document-4-en/first-section.html"]
    expect(nested).to include('http-equiv="refresh"')
    expect(nested).to include("url=/document-4-en/clause.html")
    expect(nested).to include('<link rel="canonical" href="/document-4-en/clause.html"')
    expect(nested).to include("<title>Clause</title>")

    legacy = files["legacy.html"]
    expect(legacy).to include("url=/document-4-en.html")
    expect(files["old/index.html"]).to include("url=/document-4-en.html")
    expect(files["configured.html"]).to include("url=/document-4-en.html")

    # the real route page is not replaced by a redirect stub
    expect(files["document-4-en.html"]).not_to include('http-equiv="refresh"')
  end

  it "strips the site base path and skips unsafe or colliding redirect sources" do
    redirects = [
      redirect(from: "/demo/legacy.html", to: "/demo/document-4-en.html"),
      redirect(from: "/document-4-en.html", to: "/document-4-en.html"),
      redirect(from: "/../escape.html", to: "/document-4-en.html"),
    ]
    result = site_model::StaticSerializer.new(
      model(redirects: redirects, base_path: "/demo")
    ).emit
    expect(result).to be_valid
    files = result.files.to_h { |file| [file.path, file.content] }

    expect(files["legacy.html"]).to include("url=/demo/document-4-en.html")
    expect(files).not_to have_key("../escape.html")
    expect(files["escape.html"]).to be_nil
    expect(files["document-4-en.html"]).not_to include('http-equiv="refresh"')
  end

  it "carries the redirect reason through the SiteModel builder" do
    graph = collection::Graph.new(nodes: [
      collection::InformationNode.new(
        id: "document-4-en", kind: "document", title: "Document 4",
        identity: collection::Identity.new(
          canonical: "urn:demo:1", aliases: ["ISO 32000-2"],
          content_hash: "sha256:1",
        ),
        variant: collection::Variant.new(
          edition: "1", locale: "en", language: "en", script: "Latn",
          stage: "in-force",
        ),
      ),
    ])
    view = collection::View.new(
      name: "site-pages", query: collection::NodeQuery.new(kind: "document")
    )
    layout = collection::OutputLayout.new(
      name: "site-routes", strategy: "one-entry-per-route",
      path_template: "{slug}.html"
    )
    site = collection::SiteSettings.new(redirects: [
      collection::Redirect.new(
        from: "/legacy.html", to: "/document-4-en.html", status: 301,
        reason: "alias",
      ),
      collection::Redirect.new(from: "/configured.html",
                               to: "/document-4-en.html"),
    ])
    built = site_model.build(
      graph: graph, view: view, layout: layout, site: site,
      collection: "demo", edition: "1",
    )
    expect(built.redirects.find { |item| item.from == "/legacy.html" }.reason)
      .to eq("alias")
    expect(built.redirects.find { |item| item.from == "/configured.html" }.reason)
      .to eq("configured")

    files = site_model::StaticSerializer.new(built).emit.files.to_h do |file|
      [file.path, file.content]
    end
    expect(files["legacy.html"]).to include("url=/document-4-en.html")
    expect(files["configured.html"]).to include("url=/document-4-en.html")
  end

  it "carries a redirect reason on the configuration model and the SiteBundle redirect" do
    configured = collection::Redirect.new(
      from: "/legacy.html", to: "/document-4-en.html", status: 301,
      reason: "alias",
    )
    expect(configured.reason).to eq("alias")
    yaml = "from: /legacy.html\nto: /document-4-en.html\nstatus: 301\nreason: alias\n"
    expect(collection::Redirect.from_yaml(yaml).reason).to eq("alias")
    expect(collection::Redirect.from_json(configured.to_json).reason).to eq("alias")
    expect(collection::Redirect.new(from: "/a", to: "/b").reason).to be_nil

    bundle_redirect = redirect(from: "/legacy.html", to: "/document-4-en.html")
    round_trip = bundle::Redirect.from_hash(bundle_redirect.to_hash)
    expect(round_trip.reason).to eq("alias")
  end
end
