# frozen_string_literal: true

require "spec_helper"
require "json"

RSpec.describe Metanorma::Document::SiteBundle do
  let(:bundle) { build_bundle }

  def build_route(path:, entry_id:)
    described_class::Route.new(
      path: path,
      title: entry_id.capitalize,
      kind: "page",
      entry_id: entry_id,
      variant: "latest",
      locale: "en",
      edition: "1.0",
      data_chunk: "chunks/#{entry_id}.json",
      canonical: true,
      aliases: ["/#{entry_id}/old"],
    )
  end

  def build_entry(id:, route:, parent_id: nil, ancestors: [])
    described_class::ViewEntry.new(
      id: id,
      route: route,
      title: id.capitalize,
      node_type: "clause",
      variant: "latest",
      locale: "en",
      edition: "1.0",
      parent_id: parent_id,
      ancestors: ancestors,
    )
  end

  def build_bundle(schema_version: "1.0", contract_version: "1.0")
    described_class.new(
      schema_version: schema_version,
      contract_version: contract_version,
      metadata: described_class::SiteMetadata.new(
        title: "PDFA Site",
        description: "PDF Association documents",
        site_name: "PDF Association",
        language: "en",
        direction: "ltr",
        base_url: "https://example.test",
        start_route: "/",
        keywords: %w[PDF PDFA],
      ),
      routes: [build_route(path: "/", entry_id: "home"),
               build_route(path: "/spec/", entry_id: "spec")],
      view_entries: [
        build_entry(id: "home", route: "/"),
        build_entry(id: "spec", route: "/spec/", parent_id: "home",
                    ancestors: ["home"]),
      ],
      navigation: [
        described_class::NavigationTree.new(
          id: "main", title: "Main", variant: "latest",
          entries: [
            described_class::NavigationEntry.new(
              label: "Home", title: "Home", route: "/", kind: "page",
              children: [
                described_class::NavigationEntry.new(
                  label: "Spec", title: "Spec", route: "/spec/",
                  kind: "clause", children: []
                ),
              ]
            ),
          ]
        ),
      ],
      variants: [
        described_class::VariantIndex.new(
          name: "edition", label: "Edition",
          values: [
            described_class::VariantValue.new(
              value: "1.0", label: "1.0", route: "/1.0/", default: true,
              prerelease: false
            ),
          ]
        ),
      ],
      search: described_class::SearchIndex.new(
        documents: [
          described_class::SearchDocument.new(
            id: "spec", route: "/spec/", title: "Spec", kind: "clause",
            variant: "latest", headings: %w[Scope],
            excerpt: "Scope of the document",
            facets: { "kind" => ["clause"], "locale" => ["en"] }
          ),
        ],
        facets: { "kind" => ["clause"], "locale" => ["en"] },
      ),
      theme: described_class::ThemeProfileRef.new(
        kind: "theme", name: "pdfa", version: "1.0.0",
        checksum: "sha256:abc"
      ),
      profiles: [
        described_class::ThemeProfileRef.new(
          kind: "profile", name: "pdfa-site", version: "1.0.0",
          checksum: "sha256:def"
        ),
      ],
      assets: [
        described_class::AssetRef.new(
          path: "assets/app.abc.js", kind: "script",
          media_type: "text/javascript", checksum: "sha256:123",
          size: 1024, immutable: true, preload: true
        ),
      ],
      redirects: [
        described_class::Redirect.new(
          from: "/old/", to: "/spec/", status: 301, reason: "moved",
        ),
      ],
    )
  end

  describe "serialization round-trip" do
    it "round-trips routes, view entries and navigation through JSON" do
      json = bundle.to_json
      parsed = described_class.from_json(json)

      expect(parsed.to_json).to eq(json)
      expect(parsed.schema_version).to eq("1.0")
      expect(parsed.metadata.keywords).to eq(%w[PDF PDFA])
      expect(parsed.routes.map(&:path)).to eq(["/", "/spec/"])
      expect(parsed.routes.first.aliases).to eq(["/home/old"])
      expect(parsed.view_entries[1].parent_id).to eq("home")
      expect(parsed.view_entries[1].ancestors).to eq(["home"])
      expect(parsed.navigation.first.entries.first.children.first.route)
        .to eq("/spec/")
      expect(parsed.variants.first.values.first.default).to be(true)
    end

    it "round-trips search, theme, assets and redirects through JSON" do
      json = bundle.to_json
      parsed = described_class.from_json(json)

      expect(parsed.to_json).to eq(json)
      expect(parsed.search.documents.first.headings).to eq(["Scope"])
      expect(parsed.search.documents.first.facets)
        .to eq({ "kind" => ["clause"], "locale" => ["en"] })
      expect(parsed.theme.version).to eq("1.0.0")
      expect(parsed.profiles.first.kind).to eq("profile")
      expect(parsed.assets.first.size).to eq(1024)
      expect(parsed.assets.first.immutable).to be(true)
      expect(parsed.redirects.first.status).to eq(301)
    end

    it "round-trips through YAML" do
      yaml = bundle.to_yaml
      parsed = described_class.from_yaml(yaml)

      expect(parsed.to_json).to eq(bundle.to_json)
    end

    it "serializes an empty bundle with its version fields" do
      empty = described_class.new(
        schema_version: "1.0", contract_version: "1.0",
      )
      json = empty.to_json
      expect(JSON.parse(json)).to eq(
        "schema_version" => "1.0",
        "contract_version" => "1.0",
        "routes" => [],
        "view_entries" => [],
        "navigation" => [],
        "variants" => [],
        "profiles" => [],
        "assets" => [],
        "redirects" => [],
      )
    end
  end

  describe "JSON Schema" do
    it "describes the model attributes and nested definitions" do
      schema = JSON.parse(described_class.to_json_schema)
      expect(schema["$schema"]).to eq(
        Metanorma::Document::JsonSchema::DRAFT,
      )
      expect(schema["properties"].keys).to eq(
        described_class.attributes.keys.map(&:to_s),
      )
      expect(schema["$defs"].keys).to include(
        "Route", "ViewEntry", "NavigationTree", "NavigationEntry",
        "VariantIndex", "VariantValue", "SearchDocument", "SearchIndex",
        "ThemeProfileRef", "AssetRef", "Redirect", "SiteMetadata"
      )
      expect(schema["$defs"]["NavigationEntry"]["properties"]["children"])
        .to eq(
          "type" => "array",
          "items" => { "$ref" => "#/$defs/NavigationEntry" },
        )
    end

    it "matches the committed schema file" do
      artifacts = Metanorma::Document::RenderingContract::Artifacts
      path = artifacts.absolute(artifacts::SITE_BUNDLE_SCHEMA_PATH)
      expect(File.read(path)).to eq(described_class.to_json_schema)
    end
  end

  describe "version compatibility" do
    it "accepts a bundle matching the runtime versions" do
      report = bundle.compatibility_report
      expect(report).to be_compatible
      expect(report.diagnostics).to be_empty
    end

    it "accepts an older minor version within the same major" do
      older = build_bundle(schema_version: "1.0", contract_version: "1.0")
      report = older.compatibility_report(
        runtime_schema_version: "1.1",
        runtime_contract_version: "1.1",
      )
      expect(report).to be_compatible
    end

    it "rejects a schema major version mismatch with diagnostics" do
      incompatible = build_bundle(schema_version: "2.0")
      report = incompatible.compatibility_report

      expect(report).not_to be_compatible
      diagnostic = report.diagnostics.find do |d|
        d.field == "schema_version"
      end
      expect(diagnostic.code).to eq("schema_version_incompatible")
      expect(diagnostic.severity).to eq("error")
      expect(diagnostic.expected).to eq("1.0")
      expect(diagnostic.actual).to eq("2.0")
      expect(diagnostic.message).to include("schema_version")
      expect(diagnostic).to be_error
    end

    it "rejects a newer contract minor version" do
      incompatible = build_bundle(contract_version: "1.5")
      report = incompatible.compatibility_report

      expect(report).not_to be_compatible
      diagnostic = report.diagnostics.find do |d|
        d.field == "contract_version"
      end
      expect(diagnostic.code).to eq("contract_version_incompatible")
      expect(diagnostic.expected).to eq("1.0")
      expect(diagnostic.actual).to eq("1.5")
    end

    it "reports an invalid version string" do
      invalid = build_bundle(schema_version: "v1")
      report = invalid.compatibility_report

      expect(report).not_to be_compatible
      diagnostic = report.diagnostics.first
      expect(diagnostic.code).to eq("schema_version_invalid")
      expect(diagnostic.actual).to eq("v1")
    end

    it "reports both version fields in deterministic order" do
      both = build_bundle(schema_version: "2.0", contract_version: "2.0")
      report = both.compatibility_report
      expect(report.diagnostics.map(&:field))
        .to eq(%w[schema_version contract_version])
    end

    it "serializes and round-trips the compatibility report" do
      report = build_bundle(schema_version: "2.0").compatibility_report
      json = report.to_json
      parsed = described_class::CompatibilityReport.from_json(json)

      expect(parsed.to_json).to eq(json)
      expect(parsed.compatible?).to be(false)
      expect(parsed.diagnostics.first.code)
        .to eq("schema_version_incompatible")
    end

    it "supports the class-level helper" do
      incompatible = build_bundle(schema_version: "2.0")
      report = described_class.compatibility_report(incompatible)
      expect(report).not_to be_compatible
    end
  end
end
