# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_pipeline_spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Document::Collection::Pipeline do
  let(:collection) { Metanorma::Document::Collection }
  let(:fixtures_root) do
    File.expand_path("../../../fixtures/collection/site_pipeline", __dir__)
  end
  let(:s4_dir) { File.join(fixtures_root, "s4") }
  let(:iso_dir) { File.join(fixtures_root, "iso") }
  let(:s4_config_path) { File.join(s4_dir, "config.yml") }
  let(:s4_graph_path) do
    File.join(s4_dir, "model", "collection-graph.yaml")
  end
  let(:iso_config_path) { File.join(iso_dir, "config.yml") }
  let(:iso_graph_path) do
    File.join(iso_dir, "model", "collection-graph.yaml")
  end

  def s4_pipeline(**options)
    described_class.load(
      config_path: s4_config_path, root: s4_dir, **options,
    )
  end

  def s4_graph
    collection::GraphLoader.load_file(s4_graph_path).graph
  end

  def iso_payloads(graph)
    graph.nodes.each_with_object({}) do |node, payloads|
      ref = node.payload&.ref.to_s
      next if ref.empty?

      payloads[ref] = Metanorma::Document::SiteModel::Content.new(
        media_type: "text/html",
        html: "<p>Rendered content for #{node.title}</p>",
        text: node.title,
      )
    end
  end

  def iso_pipeline(**options)
    described_class.load(
      config_path: iso_config_path,
      root: iso_dir,
      **options,
    )
  end

  def empty_dir?(dir)
    Dir.glob(File.join(dir, "**", "*")).empty?
  end

  describe "loading static configurations" do
    it "loads the S-4-shaped YAML configuration and validates it" do
      result = collection::ConfigurationLoader.load_file(s4_config_path)
      expect(result).to be_valid
      expect(result.format).to eq("yaml")

      config = result.configuration
      expect([config.collection, config.edition, config.strict])
        .to eq(["s-4", "4.10.0", true])
      expect(config.views.map(&:name)).to include(
        "leaf-pages", "part-documents", "complete-edition",
        "site-pages", "records-of-updates", "clauses"
      )
      expect(config.outputs.map(&:kind)).to include(
        "site-spa", "site-static", "html", "pdf"
      )
      expect(config.source("s4-sources").adapter).to eq("directory-tree")
      expect(config.validate).to be_valid
    end

    it "accepts the ISO 10303 adapter shape and validates its config" do
      result = collection::ConfigurationLoader.load_file(iso_config_path)
      expect(result).to be_valid
      config = result.configuration

      expect(config.source("srl-manifest").adapter)
        .to eq("metanorma-collection-manifest")
      expect(config.view("srl-concepts").query.metadata)
        .to eq("concept_type" => "entity")
      expect(config.outputs.map(&:kind)).to include(
        "site-spa", "site-static", "pdf", "document"
      )
      expect(config.validate).to be_valid
    end

    it "loads the same configuration from JSON" do
      config = collection::ConfigurationLoader
        .load_file(s4_config_path).configuration
      result = collection::ConfigurationLoader.load(
        config.to_json, format: :json, path: "config.json"
      )

      expect(result).to be_valid
      expect(result.format).to eq("json")
      expect(result.configuration.collection).to eq("s-4")
      expect(result.configuration.views.map(&:name))
        .to eq(config.views.map(&:name))
      expect(result.configuration.outputs.map(&:kind))
        .to eq(config.outputs.map(&:kind))
      expect(result.configuration.site.metadata["title"])
        .to eq("IHO S-4 Demo")
      expect(result.configuration.validate).to be_valid
    end

    it "loads the same configuration from LML" do
      require "lutaml/lml"
      require "lutaml/lml/format"

      config = collection::ConfigurationLoader
        .load_file(s4_config_path).configuration
      result = collection::ConfigurationLoader.load(
        config.to_lml, format: "lml", path: "config.lml"
      )

      expect(result).to be_valid
      expect(result.format).to eq("lml")
      expect(result.configuration.collection).to eq("s-4")
      expect(result.configuration.edition).to eq("4.10.0")
      expect(result.configuration.views.map(&:name))
        .to eq(config.views.map(&:name))
      expect(result.configuration.outputs.map(&:kind))
        .to eq(config.outputs.map(&:kind))
      expect(result.configuration.site.start_route)
        .to eq(config.site.start_route)
      expect(result.configuration.validate).to be_valid
    end

    it "exposes the Collection and Document pipeline aliases" do
      expect(collection::SitePipeline).to be(described_class)
      expect(Metanorma::Document::SitePipeline).to be(described_class)

      pipeline = described_class.load(
        config_path: s4_config_path, graph_path: s4_graph_path,
      )
      expect(pipeline.graph.nodes.length).to eq(39)
      expect(pipeline.plan(kind: "site-spa")).to be_valid
    end

    it "reports malformed, unsupported and missing configuration files" do
      malformed = collection::ConfigurationLoader.load(
        "views: [\n", format: :yaml, path: "broken.yml"
      )
      expect(malformed).not_to be_valid
      expect(malformed.error_codes).to include("invalid_configuration")
      expect(malformed.diagnostics.first.details["line"]).to be_a(Integer)

      unsupported = collection::ConfigurationLoader.load_file("config.txt")
      expect(unsupported.error_codes).to include("unsupported_config_format")

      missing = collection::ConfigurationLoader.load_file(
        File.join(s4_dir, "missing.yml"),
      )
      expect(missing.error_codes).to include("configuration_not_found")
    end
  end

  describe "loading serialized collection graphs" do
    it "loads the S-4-shaped graph document with all locale variants" do
      result = collection::GraphLoader.load_file(s4_graph_path)
      expect(result).to be_valid
      expect(result.error_codes).to be_empty
      graph = result.graph

      expect(graph.nodes.length).to eq(39)
      expect(graph.relations.length).to eq(48)
      expect(graph.nodes.map(&:kind).tally).to eq(
        "publication" => 3, "edition" => 3, "part" => 6,
        "section" => 9, "annex" => 3, "clause" => 9,
        "update-record" => 6
      )
      expect(graph.nodes.map { |node| node.variant_scope.locale }.uniq)
        .to eq(%w[en fr es])
      expect(graph.resolve("part-a-section-scope-en").title).to eq("Scope")
      expect(graph.resolve("part-a-section-scope-fr").title)
        .to eq("Champ d application")
    end

    it "loads the ISO 10303-like heterogeneous graph document" do
      result = collection::GraphLoader.load_file(iso_graph_path)
      expect(result).to be_valid
      graph = result.graph

      expect(graph.nodes.map(&:kind).tally).to eq(
        "publication" => 1, "edition" => 1, "document" => 2,
        "section" => 3, "schema" => 3, "attachment" => 3,
        "concept" => 2
      )
      expect(graph.resolve("schema:action_schema").kind).to eq("schema")
      expect(graph.resolve("attachment:annex-a").payload.ref)
        .to eq("attachments/iso-10303-41-annex-a.pdf")
      expect(graph.resolve("urn:iso:std:iso:10303:concept:action_schema:action"))
        .to eq(graph.resolve("concept:action_schema:action"))
    end

    it "loads JSON graphs and wrapped graph documents" do
      graph = s4_graph
      result = collection::GraphLoader.load(
        graph.to_json, format: :json, path: "graph.json"
      )
      expect(result).to be_valid
      expect(result.graph.nodes.map(&:id)).to eq(graph.nodes.map(&:id))

      wrapped = {
        "schema_version" => "1",
        "graph" => {
          "nodes" => [
            {
              "id" => "a",
              "kind" => "clause",
              "title" => "A",
              "identity" => {
                "canonical" => "urn:demo:a",
                "content_hash" => "sha256:a",
              },
            },
          ],
        },
      }
      wrapped_result = collection::GraphLoader.load(
        wrapped.to_yaml, format: :yaml, path: "wrapped.yml"
      )
      expect(wrapped_result).to be_valid
      expect(wrapped_result.graph.nodes.map(&:id)).to eq(["a"])
    end

    it "reports malformed and missing graph documents" do
      broken = collection::GraphLoader.load(
        "nodes: [\n", format: :yaml, path: "broken.yml"
      )
      expect(broken).not_to be_valid
      expect(broken.error_codes).to include("invalid_graph")

      missing = collection::GraphLoader.load_file(
        File.join(s4_dir, "missing-graph.yaml"),
      )
      expect(missing.error_codes).to include("graph_not_found")

      wrong_shape = collection::GraphLoader.load(
        "views: []\n", format: :yaml, path: "graph.yml"
      )
      expect(wrong_shape.error_codes).to include("invalid_graph")
    end
  end

  describe "source graph adapters" do
    it "registers the directory-tree and collection-manifest adapters" do
      expect(collection::SourceAdapter.names).to include(
        "directory-tree", "metanorma-collection-manifest",
        "collection-graph"
      )
      expect(collection::SourceAdapter.for("directory-tree"))
        .to be(collection::DirectoryTreeAdapter)
      expect(collection::SourceAdapter.for("metanorma-collection-manifest"))
        .to be(collection::CollectionManifestAdapter)

      config = collection::ConfigurationLoader
        .load_file(s4_config_path).configuration
      expect(config.validate).to be_valid
    end

    it "materializes a graph from the directory tree model file" do
      result = collection::DirectoryTreeAdapter.new(
        root: s4_dir, options: {},
      ).materialize

      expect(result).to be_valid
      expect(result.graph.nodes.length).to eq(39)
      expect(result.adapter).to eq("directory-tree")
    end

    it "materializes a graph for the legacy collection manifest shape" do
      result = collection::CollectionManifestAdapter.new(
        root: iso_dir, options: { "manifest" => "metanorma-srl.yml" },
      ).materialize

      expect(result).to be_valid
      expect(result.graph.nodes.map(&:kind)).to include(
        "document", "schema", "attachment", "concept"
      )
    end

    it "reports a clear diagnostic when no graph document exists" do
      Dir.mktmpdir("empty-tree") do |dir|
        result = collection::DirectoryTreeAdapter.new(
          root: dir, options: {},
        ).materialize
        expect(result).not_to be_valid
        expect(result.error_codes).to include("missing_graph_document")
        expect(result.diagnostics.first.details["searched"]).not_to be_empty
      end
    end
  end

  describe "S-4-shaped pipeline over one graph" do
    let(:pipeline) { s4_pipeline }

    it "plans SPA and static outputs sharing one SiteModel" do
      summary = pipeline.plan(output: "site_spa")

      expect(summary).to be_valid
      expect(summary.collection).to eq("s-4")
      expect(summary.edition).to eq("4.10.0")
      output = summary.output("site_spa")
      expect([output.kind, output.view, output.layout, output.profile,
              output.status])
        .to eq(["site-spa", "site-pages", "site-routes", "site-web",
                "planned"])
      expect(output.entry_count).to eq(21)
      expect(output.route_count).to eq(21)
      expect(output.routes).to include(
        "/s4-en/edition-4-10-0-en.html",
        "/s4-en/edition-4.10.0-en/part-a-en.html",
        "/s4-en/edition-4.10.0-en/part-a-en/" \
        "part-a-section-scope-en.html",
        "/s4-fr/edition-4.10.0-fr/part-a-fr/" \
        "part-a-section-scope-fr.html",
        "/s4-es/edition-4.10.0-es/part-b-es/part-b-annex-a-es.html",
      )
      expect(output.files).to include(
        "s4-en/edition-4.10.0-en/part-a-en/" \
        "part-a-section-scope-en.html",
      )
      expect(output.diagnostics).to be_empty

      static = pipeline.plan(output: "site_static")
      expect(static).to be_valid
      expect(static.outputs.map(&:name)).to eq(["site_static"])

      by_kind = pipeline.plan(kind: "site-spa")
      expect(by_kind).to be_valid
      expect(by_kind.outputs.map(&:name)).to eq(["site_spa"])
    end

    it "plans pdf outputs and skips unsupported output kinds" do
      summary = pipeline.plan
      expect(summary).to be_valid
      expect(summary.outputs.map(&:name)).to contain_exactly(
        "leaf_pages", "part_documents", "site_spa", "site_static",
        "records_of_updates", "clause_pages"
      )
      skipped = summary.outputs.select { |output| output.status == "skipped" }
      expect(skipped.map(&:name))
        .to contain_exactly("leaf_pages", "clause_pages")
      expect(skipped.flat_map(&:error_codes)).to be_empty
      expect(skipped.flat_map { |output| output.diagnostics.map(&:severity) })
        .to all(eq("warning"))
      pdf_output = summary.output("part_documents")
      expect(pdf_output.kind).to eq("pdf")
      expect(pdf_output.status).to eq("planned")
      expect(pdf_output.diagnostics.map(&:code))
        .not_to include("unsupported_output_kind")
      expect(summary.error_codes).to be_empty

      explicit_pdf = pipeline.plan(output: "part_documents")
      expect(explicit_pdf).to be_valid
      expect(explicit_pdf.output("part_documents").status).to eq("planned")
      expect(explicit_pdf.error_codes).not_to include("unsupported_output_kind")

      explicit = pipeline.plan(output: "leaf_pages")
      expect(explicit).not_to be_valid
      expect(explicit.error_codes).to include("unsupported_output_kind")
    end

    it "builds a declared pdf output with resolved stylesheet and sources" do
      Dir.mktmpdir("s4-pdf") do |dir|
        xsl = File.join(dir, "print.xsl")
        File.write(xsl, <<~XSL)
          <xsl:stylesheet version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>
        XSL
        xml = File.join(dir, "edition.presentation.xml")
        File.write(xml, "<metanorma/>")
        pipe = s4_pipeline(
          serializer_options: {
            stylesheet: xsl,
            presentation_xmls: { "edition-4.10.0-en" => xml },
          },
        )
        result = pipe.build(output: "part_documents", destination_root: dir)
        expect(result).to be_valid
        expect(result.error_codes).to be_empty
        output = result.output("part_documents")
        expect(output.status).to eq("emitted")
        expect(output.diagnostics.map(&:code))
          .not_to include("missing_pdf_stylesheet")
        emit = result.emit_result("part_documents")
        expect(emit.files).not_to be_empty
        expect(emit.files.map(&:media_type)).to all(eq("application/pdf"))
        emit.files.each do |file|
          expect(file.content.byteslice(0, 5)).to eq("%PDF-")
        end
        written = File.join(dir, "build", "part-documents",
                            output.files.first)
        expect(File).to exist(written)
        expect(File.binread(written, 5)).to eq("%PDF-")
      end
    end

    it "builds SPA and static outputs from the shared SiteModel" do
      Dir.mktmpdir("s4-site") do |dir|
        result = pipeline.build(destination_root: dir)
        expect(result).to be_valid
        expect(result.error_codes).to be_empty
        expect(result.output("site_spa").status).to eq("emitted")
        expect(result.output("site_static").status).to eq("emitted")
        expect(result.output("records_of_updates").status).to eq("emitted")
        expect(result.output("part_documents").status).to eq("emitted")
        expect(result.output("leaf_pages").status).to eq("skipped")
        pdf_diagnostics = result.output("part_documents")
          .diagnostics.map(&:code)
        expect(pdf_diagnostics).to include(
          "missing_pdf_stylesheet", "missing_pdf_source"
        )

        expect(result.models["site_spa"])
          .to equal(result.models["site_static"])
        spa_model = result.models["site_spa"]
        expect(spa_model).to be_valid
        expect(spa_model.routes.length).to eq(21)
        expect(File).to exist(File.join(dir, "_site", "index.html"))
        expect(File).to exist(File.join(dir, "_site", "site-bundle.json"))
        expect(File).to exist(
          File.join(dir, "_site-static", "s4-en",
                    "edition-4.10.0-en", "part-a-en",
                    "part-a-section-scope-en.html"),
        )
        expect(File).to exist(
          File.join(dir, "build", "records-of-updates",
                    "records-of-updates",
                    "part-a-section-record-of-updates-en.html"),
        )
        expect(File).not_to exist(File.join(dir, "build", "leaf-pages"))
        pdf_file = File.join(dir, "build", "part-documents",
                             result.output("part_documents").files.first)
        expect(File).to exist(pdf_file)
        expect(File.binread(pdf_file, 5)).to eq("%PDF-")
      end
    end

    it "emits SPA and static artifacts with route, context and link parity" do
      Dir.mktmpdir("s4-parity") do |dir|
        result = pipeline.build(
          output: "site_spa", destination_root: dir, write: false,
        )
        expect(result).to be_valid
        # Build both targets with a single call for parity assertions.
        both = pipeline.build(destination_root: dir)
        expect(both).to be_valid
        spa = both.emit_result("site_spa")
        static = both.emit_result("site_static")
        model = both.models["site_spa"]

        bundle = Metanorma::Document::SiteBundle.from_json(
          spa.file("site-bundle.json").content,
        )
        expect(bundle.routes.map(&:path)).to eq(model.routes.map(&:path))
        expect(model.metadata.start_route)
          .to eq("/s4-en/edition-4-10-0-en.html")
        expect(bundle.view_entries.map(&:id))
          .to eq(model.view_entries.map(&:id))
        expect(bundle.view_entries.length).to eq(21)
        expect(bundle.routes.map(&:path).uniq.length).to eq(21)
        expect(model.routes.flat_map(&:entry_ids).uniq.length).to eq(21)

        locale_index = bundle.variants.find { |index| index.name == "locale" }
        expect(locale_index.values.map(&:value)).to contain_exactly(
          "en", "fr", "es"
        )

        scope_route = model.routes.find do |route|
          route.path.end_with?("part-a-section-scope-en.html")
        end
        scope_entry = model.entry("part-a-section-scope-en")
        expect(scope_entry.route).to eq("/s4-en/edition-4.10.0-en/" \
                                        "part-a-en/part-a-section-scope-en.html")
        expect(scope_entry.title).to eq("Scope")
        expect(scope_entry.numbering).to eq("1.1.1")
        expect(scope_entry.level).to eq(3)
        expect(scope_entry.locale).to eq("en")
        expect(scope_entry.edition).to eq("4.10.0")
        expect(scope_entry.ancestors)
          .to eq(%w[s4-en edition-4.10.0-en part-a-en])
        expect(scope_entry.address)
          .to eq("urn:demo:s4#part-a-section-scope-en")
        expect(scope_entry.breadcrumb.map(&:title)).to include(
          "S-4 Edition 4.10.0", "Part A — General provisions"
        )
        expect(scope_entry.links.map(&:type)).to include("contains")

        edition_entry = model.entry("edition-4.10.0-en")
        part_link = edition_entry.links.find do |link|
          link.target == "part-a-en"
        end
        expect(part_link.route)
          .to eq("/s4-en/edition-4.10.0-en/part-a-en.html")
        expect(edition_entry.breadcrumb.map(&:id))
          .to eq(%w[s4-en edition-4.10.0-en])
        expect(edition_entry.breadcrumb.last.route)
          .to eq(edition_entry.route)

        static_page = static.file(scope_route.file_path).content
        expect(static_page).to include(
          'data-entry-id="part-a-section-scope-en"',
        )
        expect(static_page).to include(
          '<span class="entry-numbering">1.1.1</span>',
        )
        expect(static_page).to include(
          'href="/s4-en/edition-4.10.0-en/part-a-en.html"',
        )
        expect(static_page).to include('hreflang="fr"')
        expect(static_page).not_to include("Champ d application")

        french_scope_route = model.routes.find do |route|
          route.path.end_with?("part-a-section-scope-fr.html")
        end
        french_page = static.file(french_scope_route.file_path).content
        expect(french_page).to include("Champ d application")

        chunk = JSON.parse(spa.file(scope_route.data_chunk).content)
        expect(chunk["route"]["path"]).to eq(scope_route.path)
        expect(chunk["entries"].map { |entry| entry["id"] })
          .to eq(scope_route.entry_ids)
        chunk_entry = chunk["entries"].first
        expect(chunk_entry["numbering"]).to eq("1.1.1")
        expect(chunk_entry["ancestors"])
          .to eq(%w[s4-en edition-4.10.0-en part-a-en])
        expect(chunk_entry["title"]).to eq("Scope")

        edition_page = static.file("s4-en/edition-4-10-0-en.html").content
        expect(edition_page).to include(
          'data-link-type="contains" data-link-target="part-a-en"',
        )
        expect(edition_page).to include(
          'href="/s4-en/edition-4.10.0-en/part-a-en.html"',
        )
      end
    end

    it "renders grouped records-of-updates pages without slicing nodes" do
      graph = s4_graph
      before = graph.nodes.map { |node| [node.id, node.title] }
      Dir.mktmpdir("s4-rou") do |dir|
        result = pipeline.build(
          output: "records_of_updates", destination_root: dir,
        )
        expect(result).to be_valid
        model = result.models["records_of_updates"]

        expect(model.routes.map(&:path)).to contain_exactly(
          "/records-of-updates/part-a-section-record-of-updates-en.html",
          "/records-of-updates/part-a-section-record-of-updates-fr.html",
          "/records-of-updates/part-a-section-record-of-updates-es.html",
        )
        expect(model.view_entries.length).to eq(6)
        expect(model.routes.map(&:entry_ids).flatten.length).to eq(6)

        english = model.routes.find { |route| route.path.include?("-en.") }
        expect(english.entry_ids).to contain_exactly(
          "update-record-1-en", "update-record-2-en"
        )
        expect(model.entry("update-record-1-en").ancestors)
          .to eq(%w[s4-en edition-4.10.0-en part-a-en
                    part-a-section-record-of-updates-en])
        html = result.emit_result("records_of_updates")
          .file(english.file_path).content
        expect(html).to include(
          'data-entry-id="update-record-1-en"',
          'data-entry-id="update-record-2-en"',
          "Update 1 — Draft edition",
          "Update 2 — 2010 edition",
          "Record of updates",
        )
      end
      expect(graph.nodes.map { |node| [node.id, node.title] }).to eq(before)
      expect(graph.nodes.length).to eq(39)
    end
  end

  describe "ISO 10303-like pipeline with heterogeneous nodes" do
    let(:pipeline) do
      graph = collection::GraphLoader.load_file(iso_graph_path).graph
      iso_pipeline(builder_options: { payloads: iso_payloads(graph) })
    end

    it "plans and builds documents, schemas, attachments and concepts" do
      summary = pipeline.plan
      expect(summary).to be_valid
      expect(summary.outputs.map(&:name)).to contain_exactly(
        "srl-site-spa", "srl-site-static", "srl-documents-pdf",
        "srl-documents-model"
      )
      spa_plan = summary.output("srl-site-spa")
      static_plan = summary.output("srl-site-static")
      expect(spa_plan.entry_count).to eq(10)
      expect(static_plan.entry_count).to eq(10)
      expect(spa_plan.routes).to include(
        "/srl/document/document-iso-10303-41/index.html",
        "/srl/schema/schema-action-schema/index.html",
        "/srl/attachment/attachment-schema-doc-action-schema/index.html",
        "/srl/concept/concept-action-schema-action/index.html",
      )
      expect(static_plan.routes).to include(
        "/srl/document/document-iso-10303-41.html",
        "/srl/attachment/attachment-schema-doc-action-schema.html",
      )

      Dir.mktmpdir("iso-site") do |dir|
        result = pipeline.build(destination_root: dir)
        expect(result).to be_valid
        expect(result.error_codes).to be_empty
        model = result.models["srl-site-spa"]
        expect(model).to be_valid
        expect(model.error_codes).to be_empty
        expect(result.emit_result("srl-site-spa")
                 .file("site-bundle.json")).not_to be_nil
        expect(result.emit_result("srl-site-static")
                 .file("document/document-iso-10303-41.html")).not_to be_nil
      end
    end

    it "resolves document, schema, attachment and concept links" do
      Dir.mktmpdir("iso-links") do |dir|
        result = pipeline.build(
          output: "srl-site-static", destination_root: dir,
        )
        expect(result).to be_valid
        model = result.models["srl-site-static"]
        emit = result.emit_result("srl-site-static")

        document = model.entry("document:iso-10303-41")
        schema_link = document.links.find do |link|
          link.type == "references-schema-entity"
        end
        expect(schema_link.target).to eq("schema:action_schema")
        expect(schema_link.route)
          .to eq("/srl/schema/schema-action-schema.html")

        concept_link = document.links.find do |link|
          link.type == "uses-concept"
        end
        expect(concept_link.route)
          .to eq("/srl/concept/concept-action-schema-action.html")

        cross_doc = document.links.find { |link| link.type == "xref" }
        expect(cross_doc.route)
          .to eq("/srl/document/document-iso-10303-42.html")

        attachment = model.entry("attachment:schema-doc-action_schema")
        attachment_of = attachment.links.find do |link|
          link.type == "attachment-of"
        end
        expect(attachment_of.route)
          .to eq("/srl/document/document-iso-10303-41.html")
        derived = attachment.links.find { |link| link.type == "derived-from" }
        expect(derived.route)
          .to eq("/srl/schema/schema-action-schema.html")

        schema = model.entry("schema:activity_arm")
        use_link = schema.links.find { |link| link.type == "schema-use" }
        expect(use_link.target).to eq("schema:activity_method_arm")
        expect(use_link.route)
          .to eq("/srl/schema/schema-activity-method-arm.html")

        document_html = emit.file(
          "document/document-iso-10303-41.html",
        ).content
        expect(document_html).to include(
          'href="/srl/schema/schema-action-schema.html"',
        )
        expect(document_html).to include(
          'data-link-type="references-schema-entity"',
        )
        expect(document_html).to include(
          "<p>Rendered content for ISO 10303-41 — Fundamentals of " \
          "product description and support</p>",
        )
        attachment_html = emit.file(
          "attachment/attachment-schema-doc-action-schema.html",
        ).content
        expect(attachment_html).to include(
          'href="/srl/document/document-iso-10303-41.html"',
        )
        expect(attachment_html).to include("Schema documentation: action_schema")
      end
    end

    it "renders the same payload content in SPA chunks and static pages" do
      Dir.mktmpdir("iso-content") do |dir|
        result = pipeline.build(destination_root: dir)
        expect(result).to be_valid
        spa = result.emit_result("srl-site-spa")
        static = result.emit_result("srl-site-static")
        model = result.models["srl-site-spa"]

        route = model.routes.find do |item|
          item.path == "/srl/document/document-iso-10303-41/index.html"
        end
        chunk = JSON.parse(spa.file(route.data_chunk).content)
        chunk_html = chunk["entries"].first["content"]["html"]
        expect(chunk_html).to include(
          "<p>Rendered content for ISO 10303-41",
        )
        static_html = static.file(
          "document/document-iso-10303-41.html",
        ).content
        expect(static_html).to include(chunk_html)
        expect(static_html).to include('class="entry-content"')
      end
    end
  end

  describe "validation failures stop before writing" do
    let(:graph) { s4_graph }

    def loaded_s4_config
      collection::ConfigurationLoader.load_file(s4_config_path).configuration
    end

    it "reports unresolved view, layout and profile references" do
      config = loaded_s4_config
      output = config.output("site_spa")
      output.view = "missing-view"
      output.layout = "missing-layout"
      output.profile = "missing-profile"
      pipeline = described_class.new(configuration: config, graph: graph)

      summary = pipeline.plan(output: "site_spa")
      expect(summary).not_to be_valid
      expect(summary.error_codes).to include(
        "unresolved_view", "unresolved_layout", "unresolved_profile"
      )
      expect(summary.output("site_spa").status).to eq("failed")

      Dir.mktmpdir("unresolved") do |dir|
        result = pipeline.build(output: "site_spa", destination_root: dir)
        expect(result).not_to be_valid
        expect(empty_dir?(dir)).to be(true)
      end
    end

    it "reports an empty view" do
      config = loaded_s4_config
      config.view("site-pages").query = collection::NodeQuery.new(
        kind: "does-not-exist",
      )
      pipeline = described_class.new(configuration: config, graph: graph)

      summary = pipeline.plan(output: "site_spa")
      expect(summary).not_to be_valid
      expect(summary.error_codes).to include("empty_view")

      Dir.mktmpdir("empty-view") do |dir|
        result = pipeline.build(output: "site_spa", destination_root: dir)
        expect(result).not_to be_valid
        expect(result.error_codes).to include("empty_view")
        expect(empty_dir?(dir)).to be(true)
      end
    end

    it "reports route collisions from the routing policy" do
      collision_graph = collection::Graph.new(
        nodes: [
          collection_node("alpha", "clause", "Alpha"),
          collection_node("alpha.html", "clause", "Alpha HTML"),
        ],
      )
      config = collection::RenderingConfiguration.new(
        collection: "collision",
        views: [
          collection::View.new(
            name: "clauses",
            query: collection::NodeQuery.new(kind: "clause"),
          ),
        ],
        layouts: [
          collection::OutputLayout.new(
            name: "routes", strategy: "one-entry-per-route",
            path_template: "{id}"
          ),
        ],
        profiles: [
          collection::ProfileReference.new(name: "site-web", kind: "site",
                                           version: "1"),
        ],
        outputs: [
          collection::OutputConfig.new(
            name: "site_spa", kind: "site-spa", view: "clauses",
            layout: "routes", profile: "site-web", destination: "out"
          ),
        ],
        site: collection::SiteSettings.new(
          base_url: "https://example.org",
          routing_policy: collection::RoutingPolicy.new(
            html_extension_style: "drop",
          ),
        ),
      )
      expect(config.validate).to be_valid
      pipeline = described_class.new(
        configuration: config, graph: collision_graph,
      )

      summary = pipeline.plan(output: "site_spa")
      expect(summary).not_to be_valid
      expect(summary.error_codes).to include("route_collision")

      Dir.mktmpdir("collision") do |dir|
        result = pipeline.build(output: "site_spa", destination_root: dir)
        expect(result).not_to be_valid
        expect(empty_dir?(dir)).to be(true)
      end
    end

    it "stops on an invalid configuration before writing" do
      Dir.mktmpdir("invalid-config") do |dir|
        bad_config = File.join(dir, "config.yml")
        File.write(bad_config, "views: [\n")
        pipeline = described_class.load(
          config_path: bad_config, graph_path: s4_graph_path,
        )
        result = pipeline.build(destination_root: dir)
        expect(result).not_to be_valid
        expect(result.error_codes).to include("invalid_configuration")
        expect(Dir.children(dir)).to eq(["config.yml"])
      end
    end

    it "stops when the graph document cannot be loaded" do
      Dir.mktmpdir("missing-graph") do |dir|
        pipeline = described_class.load(
          config_path: s4_config_path,
          graph_path: File.join(s4_dir, "missing-graph.yaml"),
        )
        summary = pipeline.plan(output: "site_spa")
        expect(summary).not_to be_valid
        expect(summary.error_codes).to include("graph_not_found")

        result = pipeline.build(output: "site_spa", destination_root: dir)
        expect(result).not_to be_valid
        expect(empty_dir?(dir)).to be(true)
      end
    end

    it "reports unresolved and ambiguous output references" do
      pipeline = s4_pipeline
      missing = pipeline.plan(output: "not-an-output")
      expect(missing).not_to be_valid
      expect(missing.error_codes).to include("unresolved_output")

      ambiguous = pipeline.plan(kind: "site-static")
      expect(ambiguous).not_to be_valid
      expect(ambiguous.error_codes).to include("ambiguous_output")
    end
  end

  describe "machine-readable result summary" do
    it "serializes a plan summary as deterministic JSON" do
      pipeline = s4_pipeline
      first = pipeline.plan(output: "site_spa")
      second = pipeline.plan(output: "site_spa")

      expect(first.to_json).to eq(second.to_json)
      payload = JSON.parse(first.to_json)
      expect(payload["valid"]).to be(true)
      expect(payload["collection"]).to eq("s-4")
      expect(payload["outputs"].first["name"]).to eq("site_spa")
      expect(payload["outputs"].first["routes"])
        .to include("/s4-en/edition-4-10-0-en.html")
      expect(payload["outputs"].first["status"]).to eq("planned")
    end

    it "exposes a build summary with emitted files and statuses" do
      Dir.mktmpdir("summary") do |dir|
        result = s4_pipeline.build(
          output: "site_spa", destination_root: dir,
        )
        expect(result).to be_valid
        payload = JSON.parse(result.summary.to_json)
        output = payload["outputs"].first
        expect(output["status"]).to eq("emitted")
        expect(output["entry_count"]).to eq(21)
        expect(output["route_count"]).to eq(21)
        expect(output["files"]).to include("site-bundle.json", "index.html")
        expect(output["file_count"]).to eq(output["files"].length)
        expect(result.model("site_spa")).to be_a(
          Metanorma::Document::SiteModel,
        )
      end
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
