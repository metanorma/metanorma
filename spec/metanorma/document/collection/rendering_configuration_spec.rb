# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Collection::RenderingConfiguration do
  subject(:config) { build_config }

  let(:collection) { Metanorma::Document::Collection }

  def build_view(name, kind)
    collection::View.new(
      name: name,
      query: collection::NodeQuery.new(kind: kind),
    )
  end

  def build_config
    collection::RenderingConfiguration.new(
      schema_version: "1",
      sources: [
        collection::SourceConfig.new(
          name: "collections",
          adapter: "manifest",
          root: "../mn-samples-s4",
        ),
        collection::SourceConfig.new(
          name: "upstream",
          adapter: "manifest",
          url: "https://example.org/spec.git",
          ref: "main",
          ref_patterns: ["refs/tags/*"],
          start_paths: ["docs"],
          include_patterns: ["**/*.adoc"],
          exclude_patterns: ["drafts/**"],
          credentials_ref: "spec-token",
          options: { "shallow" => true },
        ),
      ],
      collection: "s4",
      edition: "4.10.0",
      query: collection::NodeQuery.new(kind: "publication"),
      variants: collection_variant(edition: "4.10.0", locale: "en"),
      parameters: [
        collection::Parameter.new(name: "locale", value: "en"),
        collection::Parameter.new(name: "draft", default: "false",
                                  type: "boolean"),
      ],
      views: [
        build_view("clauses", "clause"),
        build_view("sections", "section"),
      ],
      layouts: [
        collection::OutputLayout.new(
          name: "one-per-route",
          strategy: "one-entry-per-route",
          path_template: "{kind}/{slug}.html",
        ),
        collection::OutputLayout.new(
          name: "one-per-file",
          strategy: "one-entry-per-file",
          path_template: "{ancestor_path}/{id}.html",
        ),
        collection::OutputLayout.new(
          name: "grouped-sections",
          strategy: "grouped",
          group_by: "parent",
          path_template: "parts/{group}/index.html",
        ),
        collection::OutputLayout.new(
          name: "whole",
          strategy: "single-publication",
          path_template: "publication.pdf",
        ),
      ],
      profiles: [
        collection::ProfileReference.new(name: "web", kind: "site",
                                         version: "1.0.0"),
        collection::ProfileReference.new(name: "print", kind: "pdf",
                                         version: "1.0.0"),
      ],
      outputs: [
        collection::OutputConfig.new(
          name: "site_spa", kind: "site-spa", view: "clauses",
          layout: "one-per-route", profile: "web",
          destination: "_site", options: { "lazy" => true }
        ),
        collection::OutputConfig.new(
          name: "site_static", kind: "site-static", view: "sections",
          layout: "one-per-file", profile: "web",
          destination: "_site-static"
        ),
        collection::OutputConfig.new(
          name: "pdf", kind: "pdf", view: "clauses",
          layout: "whole", profile: "print",
          destination: "build/pdf"
        ),
      ],
      site: collection::SiteSettings.new(
        base_url: "https://example.org/docs",
        base_path: "/docs",
        start_route: "index.html",
        routing_policy: collection::RoutingPolicy.new(
          html_extension_style: "indexify",
          trailing_slash: true,
          case_sensitive: false,
          latest_segment: "current",
          prerelease_segment: "preview",
        ),
        redirects: [
          collection::Redirect.new(from: "old.html", to: "new.html",
                                   status: 302),
        ],
        nav_override: "nav.yml",
        search: { "enabled" => true },
        feeds: { "atom" => "feed.xml" },
        metadata: { "title" => "Demo" },
        edit_url: "https://example.org/edit/{path}",
      ),
      extensions: [
        collection::ExtensionReference.new(
          name: "pdf-tools", kind: "serializer", version: "2.1.0",
          options: { "mode" => "strict" }
        ),
      ],
      strict: true,
    )
  end

  describe "valid configuration" do
    it "validates without diagnostics" do
      result = config.validate
      expect(result).to be_valid
      expect(result.diagnostics).to be_empty
    end

    it "looks up named models by name" do
      expect(config.view("clauses").query.kind).to eq("clause")
      expect(config.layout("whole").strategy).to eq("single-publication")
      expect(config.profile("web").kind).to eq("site")
      expect(config.source("collections").adapter).to eq("manifest")
      expect(config.output("pdf").kind).to eq("pdf")
      expect(config.extension("pdf-tools").version).to eq("2.1.0")
    end

    it "returns nil for missing names" do
      expect([config.view("missing"), config.layout("missing"),
              config.profile("missing"), config.source("missing"),
              config.output("missing"), config.extension("missing")])
        .to all(be_nil)
    end
  end

  describe "serialization" do
    let(:static_yaml) do
      <<~YAML
        schema_version: "1"
        sources:
          - adapter: manifest
            root: ../demo
        collection: demo
        edition: "1"
        variants:
          edition: "1"
          locale: en
        parameters:
          - name: locale
            value: en
        views:
          - name: clauses
            query:
              kind: clause
        layouts:
          - name: routes
            strategy: one-entry-per-route
            path_template: "{kind}/{slug}.html"
        profiles:
          - name: web
            kind: site
        outputs:
          - name: spa
            kind: site-spa
            view: clauses
            layout: routes
            profile: web
            destination: _site
        site:
          base_url: https://example.org
          routing_policy:
            html_extension_style: indexify
        extensions:
          - name: pdf-tools
            version: 1.0.0
        strict: true
      YAML
    end

    it "round-trips top-level settings, sources and parameters through YAML" do
      parsed = described_class.from_yaml(config.to_yaml)
      expect([parsed.schema_version, parsed.collection, parsed.edition,
              parsed.strict]).to eq(["1", "s4", "4.10.0", true])
      expect(parsed.query.kind).to eq("publication")
      expect([parsed.variants.edition, parsed.variants.locale])
        .to eq(["4.10.0", "en"])
      expect(parsed.sources.map(&:name)).to eq(%w[collections upstream])
      upstream = parsed.source("upstream")
      expect([upstream.url, upstream.ref])
        .to eq(["https://example.org/spec.git", "main"])
      expect([upstream.ref_patterns, upstream.start_paths,
              upstream.include_patterns, upstream.exclude_patterns])
        .to eq([["refs/tags/*"], ["docs"], ["**/*.adoc"], ["drafts/**"]])
      expect(upstream.credentials_ref).to eq("spec-token")
      expect(upstream.options["shallow"]).to be(true)
      expect(parsed.parameters.map(&:name)).to eq(%w[locale draft])
      expect(parsed.parameters.last.type).to eq("boolean")
      expect(parsed.validate).to be_valid
    end

    it "round-trips views, layouts, profiles and outputs through YAML" do
      parsed = described_class.from_yaml(config.to_yaml)
      expect(parsed.views.map(&:name)).to eq(%w[clauses sections])
      expect(parsed.view("sections").query.kind).to eq("section")
      expect(parsed.layouts.map(&:name))
        .to eq(%w[one-per-route one-per-file grouped-sections whole])
      expect([parsed.layout("grouped-sections").group_by,
              parsed.layout("one-per-file").path_template])
        .to eq(["parent", "{ancestor_path}/{id}.html"])
      expect(parsed.profiles.map(&:name)).to eq(%w[web print])
      expect(parsed.profile("print").version).to eq("1.0.0")
      expect(parsed.outputs.map(&:name)).to eq(%w[site_spa site_static pdf])
      spa = parsed.output("site_spa")
      expect([spa.kind, spa.view, spa.layout, spa.profile, spa.destination])
        .to eq(["site-spa", "clauses", "one-per-route", "web", "_site"])
      expect(spa.options["lazy"]).to be(true)
      expect(parsed.validate).to be_valid
    end

    it "round-trips site settings and extensions through YAML" do
      parsed = described_class.from_yaml(config.to_yaml)
      site = parsed.site
      expect([site.base_url, site.base_path, site.start_route])
        .to eq(["https://example.org/docs", "/docs", "index.html"])
      policy = site.routing_policy
      expect([policy.html_extension_style, policy.trailing_slash,
              policy.latest_segment]).to eq(["indexify", true, "current"])
      redirect = site.redirects.first
      expect([redirect.from, redirect.to, redirect.status])
        .to eq(["old.html", "new.html", 302])
      expect([site.nav_override, site.edit_url])
        .to eq(["nav.yml", "https://example.org/edit/{path}"])
      expect([site.search["enabled"], site.feeds["atom"],
              site.metadata["title"]]).to eq([true, "feed.xml", "Demo"])
      expect(parsed.extensions.map(&:name)).to eq(["pdf-tools"])
      extension = parsed.extension("pdf-tools")
      expect([extension.kind, extension.options["mode"]])
        .to eq(["serializer", "strict"])
      expect(parsed.validate).to be_valid
    end

    it "round-trips through JSON" do
      parsed = described_class.from_json(config.to_json)
      expect([parsed.collection, parsed.strict]).to eq(["s4", true])
      expect(parsed.views.map(&:name)).to eq(%w[clauses sections])
      expect(parsed.outputs.map(&:kind)).to eq(%w[site-spa site-static pdf])
      expect(parsed.site.routing_policy.html_extension_style)
        .to eq("indexify")
      expect(parsed.site.routing_policy.trailing_slash).to be(true)
      expect(parsed.site.redirects.first.status).to eq(302)
      expect(parsed.layouts.last.path_template).to eq("publication.pdf")
      expect(parsed.validate).to be_valid
    end

    it "loads a static YAML configuration" do
      parsed = described_class.from_yaml(static_yaml)
      expect(parsed.sources.first.adapter).to eq("manifest")
      expect(parsed.view("clauses").query.kind).to eq("clause")
      expect(parsed.output("spa").layout).to eq("routes")
      expect(parsed.site.routing_policy.html_extension_style)
        .to eq("indexify")
      expect(parsed.strict).to be(true)
      expect(parsed.validate).to be_valid
    end
  end

  describe "reference and configuration diagnostics" do
    it "reports unresolved view, layout and profile references" do
      invalid = collection::RenderingConfiguration.new(
        views: [build_view("clauses", "clause")],
        layouts: [collection::OutputLayout.new(name: "routes")],
        profiles: [collection::ProfileReference.new(name: "web")],
        outputs: [
          collection::OutputConfig.new(
            name: "spa", kind: "site-spa", view: "missing",
            layout: "missing-layout", profile: "missing-profile"
          ),
        ],
      )
      result = invalid.validate

      expect(result.error_codes).to contain_exactly(
        "unresolved_view", "unresolved_layout", "unresolved_profile"
      )
      expect(result.errors.map(&:subject)).to eq(%w[spa spa spa])
      expect(result.errors.map { |diagnostic| diagnostic.details["view"] })
        .to include("missing")
      expect(result.errors.map { |diagnostic| diagnostic.details["layout"] })
        .to include("missing-layout")
      expect(result.errors.map { |diagnostic| diagnostic.details["profile"] })
        .to include("missing-profile")
    end

    it "reports unknown adapters and incomplete sources" do
      invalid = collection::RenderingConfiguration.new(
        sources: [
          collection::SourceConfig.new(name: "unknown", adapter: "ftp",
                                       root: "/tmp/source"),
          collection::SourceConfig.new(name: "no-root", adapter: "manifest"),
          collection::SourceConfig.new(name: "empty"),
        ],
      )
      result = invalid.validate

      unknown = result.errors.find do |diagnostic|
        diagnostic.code == "unknown_source_adapter"
      end
      expect(unknown).not_to be_nil
      expect(unknown.details["adapter"]).to eq("ftp")
      expect(unknown.details["known"]).to include("manifest")
      expect(result.error_codes.count("invalid_source")).to eq(3)
    end

    it "accepts adapters provided to validation" do
      custom = collection::RenderingConfiguration.new(
        sources: [
          collection::SourceConfig.new(name: "custom", adapter: "package",
                                       root: "../bundle"),
        ],
      )
      expect(custom.validate(adapters: %w[manifest package])).to be_valid
      expect(custom.validate.error_codes).to include("unknown_source_adapter")
    end

    it "reports duplicate names" do
      invalid = collection::RenderingConfiguration.new(
        views: [build_view("clauses", "clause"),
                build_view("clauses", "section")],
        outputs: [
          collection::OutputConfig.new(name: "site", kind: "site-spa"),
          collection::OutputConfig.new(name: "site", kind: "site-static"),
        ],
      )
      result = invalid.validate

      duplicates = result.errors.select do |diagnostic|
        diagnostic.code == "duplicate_name"
      end
      expect(duplicates.length).to eq(2)
      expect(duplicates.map { |diagnostic| diagnostic.details["section"] })
        .to contain_exactly("view", "output")
    end

    it "reports invalid outputs, layouts, profiles, extensions and parameters" do
      invalid = collection::RenderingConfiguration.new(
        outputs: [collection::OutputConfig.new(name: "out")],
        layouts: [
          collection::OutputLayout.new(name: "bad-strategy",
                                       strategy: "nonsense"),
          collection::OutputLayout.new(name: "bad-grouped",
                                       strategy: "grouped"),
          collection::OutputLayout.new(name: "bad-token",
                                       path_template: "{bogus}.html"),
        ],
        profiles: [collection::ProfileReference.new(kind: "site")],
        extensions: [collection::ExtensionReference.new(version: "1.0.0")],
        parameters: [collection::Parameter.new(value: "x")],
      )
      codes = invalid.validate.error_codes

      expect(codes).to include(
        "invalid_output", "unknown_layout_strategy", "missing_group_by",
        "unknown_path_token", "invalid_profile", "invalid_extension",
        "invalid_parameter"
      )
    end

    it "reports invalid views and query predicates" do
      bad_predicate = collection::Predicate.new(
        field: "kind", operator: "bogus", value: "clause",
      )
      bad_query = collection::NodeQuery.new(predicates: [bad_predicate])
      invalid = collection::RenderingConfiguration.new(
        query: collection::NodeQuery.new(
          predicates: [
            collection::Predicate.new(field: "bogus", operator: "eq",
                                      value: "x"),
          ],
        ),
        views: [
          collection::View.new(name: "bad", query: bad_query),
          collection::View.new(name: "no-query"),
          collection::View.new(query: collection::NodeQuery.new(kind: "x")),
        ],
      )
      result = invalid.validate

      expect(result.error_codes.count("invalid_query_predicate")).to eq(2)
      expect(result.error_codes.count("invalid_view")).to eq(2)
    end

    it "reports invalid site routing policy and redirects" do
      invalid = collection::RenderingConfiguration.new(
        site: collection::SiteSettings.new(
          routing_policy: collection::RoutingPolicy.new(
            html_extension_style: "weird",
          ),
          redirects: [
            collection::Redirect.new(from: "old.html"),
            collection::Redirect.new(from: "a.html", to: "b.html"),
          ],
        ),
      )
      codes = invalid.validate.error_codes

      expect(codes).to include("invalid_routing_policy", "invalid_redirect")
      expect(codes.count("invalid_redirect")).to eq(1)
    end
  end

  describe "one static configuration across views and layouts" do
    let(:graph) { collection_section_graph }

    it "drives multiple view and layout combinations over the same graph" do
      clause_entries = config.view("clauses").entries(graph)
      section_entries = config.view("sections").entries(graph)
      expect([clause_entries.map { |entry| entry.node.id },
              section_entries.map { |entry| entry.node.id }])
        .to eq([%w[clause-1 clause-2 clause-3],
                %w[section-1 section-2]])

      spa_result = config.layout(config.output("site_spa").layout)
        .envelopes(clause_entries)
      expect([spa_result.valid?, spa_result.paths])
        .to eq([true, %w[clause/clause-1.html clause/clause-2.html
                         clause/clause-3.html]])

      static_result = config.layout(config.output("site_static").layout)
        .envelopes(section_entries)
      expect([static_result.valid?, static_result.paths])
        .to eq([true, %w[pub/ed/part-a/section-1.html
                         pub/ed/part-a/section-2.html]])

      pdf_result = config.layout(config.output("pdf").layout)
        .envelopes(clause_entries)
      expect([pdf_result.valid?, pdf_result.paths,
              pdf_result.envelopes.first.node_ids])
        .to eq([true, ["publication.pdf"],
                %w[clause-1 clause-2 clause-3]])

      grouped_result = config.layout("grouped-sections")
        .envelopes(section_entries)
      expect([grouped_result.paths, grouped_result.envelopes.first.node_ids])
        .to eq([["parts/part-a/index.html"], %w[section-1 section-2]])

      expect([spa_result.envelopes.first.entries.first.node,
              pdf_result.envelopes.first.entries.first.node])
        .to all(equal(graph.resolve("clause-1")))
      expect(graph.nodes.length).to eq(9)
    end
  end
end
