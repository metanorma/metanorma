# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers, Metrics/AbcSize
require_relative "../../../support/site_pipeline_spec_helper"
require "fileutils"
require "json"
require "tmpdir"
require "yaml"

RSpec.describe "ISO 10303 SMOL collection pipeline" do
  let(:collection) { Metanorma::Document::Collection }
  let(:pipeline_class) { Metanorma::Document::Collection::Pipeline }
  let(:smol_document_count) { 3 }
  let(:smol_section_count) { 20 }
  let(:smol_schema_count) { 29 }
  let(:smol_concept_count) { 609 }

  def shared_collections
    %w[smol smrl srl]
  end

  def payload_for(family, ref, media_type)
    collection::PayloadReference.new(
      family: family, ref: ref, media_type: media_type,
    )
  end

  def smol_node(id, kind, title, **options)
    metadata = (options[:metadata] || {}).merge(
      "collections" => options.fetch(:collections, shared_collections),
    )
    collection_node(
      id, kind, title,
      canonical: options[:canonical],
      aliases: options[:aliases] || [],
      variant: options[:variant],
      metadata: metadata,
      payload: options[:payload]
    )
  end

  # Builds an ISO 10303-shaped graph document with SMOL's declared scope
  # (3 documents, 20 sections, 29 schemas, 609 concepts) plus SRL-only
  # decoy nodes sharing the same graph.
  def smol_graph
    nodes = []
    relations = []

    nodes << smol_node(
      "publication:smol", "publication", "ISO 10303 SMOL",
      collections: ["smol"]
    )
    nodes << smol_node(
      "edition:smol:12", "edition", "ISO 10303 SMOL Edition 12",
      collections: ["smol"], metadata: { "edition" => "12" },
      variant: collection_variant(edition: "12", language: "en")
    )
    relations << collection_relation(
      "contains", "publication:smol", "edition:smol:12",
      order: 1, role: "edition"
    )

    document_ids = %w[41 42 43].map { |part| "document:iso-10303-#{part}" }
    section_counts = { "41" => 8, "42" => 6, "43" => 6 }
    document_ids.each_with_index do |doc_id, index|
      part = document_ids[index].split("-").last
      nodes << smol_node(
        doc_id, "document",
        "Industrial automation: Product data: Part #{part}",
        metadata: {
          "directory" => "iso-10303-#{part}",
          "doctype" => "international-standard",
          "docnumber" => "10303",
          "partnumber" => part,
          "title_main_en" => "Product data representation and exchange",
          "title_part_en" => "Part #{part}",
        },
        variant: collection_variant(edition: (8 + index).to_s,
                                    language: "en"),
        payload: payload_for("metanorma-document",
                             "documents/iso-10303-#{part}",
                             "application/vnd.metanorma+adoc")
      )
      relations << collection_relation(
        "spine", "edition:smol:12", doc_id, order: index + 1, role: "member"
      )
      section_counts[part].times do |section_index|
        order = section_index + 1
        section_id = "section:iso-10303-#{part}:sec-#{order}"
        nodes << smol_node(
          section_id, "section", "Section #{order} of Part #{part}",
          metadata: { "document" => "iso-10303-#{part}", "order" => order },
          variant: collection_variant(edition: (8 + index).to_s,
                                      language: "en"),
          payload: payload_for(
            "metanorma-document",
            "documents/iso-10303-#{part}/sections/sec-#{order}.adoc",
            "application/vnd.metanorma+adoc",
          )
        )
        relations << collection_relation(
          "contains", doc_id, section_id, order: order, role: "section"
        )
      end
    end

    smol_schema_count.times do |schema_index|
      schema_id = "schema:schema_#{schema_index}"
      nodes << smol_node(
        schema_id, "schema", "schema_#{schema_index}",
        metadata: { "schema_id" => "schema_#{schema_index}",
                    "declared_name" => "schema_#{schema_index}",
                    "interface_count" => schema_index % 3 },
        payload: payload_for("expressir", "schemas/schema_#{schema_index}.exp",
                             "application/express")
      )
      relations << collection_relation(
        "contains", document_ids.first, schema_id,
        order: schema_index + 1, role: "schema"
      )
      relations << collection_relation(
        "references-schema-entity", document_ids.first, schema_id,
        role: "declared-schema"
      )
      relations << collection_relation(
        "schema-reference", schema_id,
        "schema:schema_#{(schema_index + 1) % smol_schema_count}",
        role: "REFERENCE"
      )

      21.times do |concept_index|
        concept_id = "concept:schema_#{schema_index}.entity_#{concept_index}"
        nodes << smol_node(
          concept_id, "concept", "entity_#{concept_index}",
          metadata: {
            "concept_type" => "entity",
            "schema_id" => "schema_#{schema_index}",
            "entity_name" => "entity_#{concept_index}",
          },
          payload: payload_for(
            "glossarist",
            "concepts/schema_#{schema_index}.entity_#{concept_index}.yaml",
            "application/yaml",
          )
        )
        relations << collection_relation(
          "contains", schema_id, concept_id,
          order: concept_index + 1, role: "concept"
        )
        relations << collection_relation(
          "derived-from", concept_id, schema_id, role: "schema-entity"
        )
      end
    end

    decoy_docs = %w[srl-decoy-1 srl-decoy-2]
    nodes << smol_node("publication:srl", "publication", "SRL Decoy",
                       collections: ["srl"])
    nodes << smol_node(
      "edition:srl:12", "edition", "SRL Decoy Edition 12",
      collections: ["srl"], metadata: { "edition" => "12" },
      variant: collection_variant(edition: "12", language: "en")
    )
    relations << collection_relation(
      "contains", "publication:srl", "edition:srl:12",
      order: 1, role: "edition"
    )
    decoy_docs.each_with_index do |doc_id, index|
      nodes << smol_node(
        "document:#{doc_id}", "document", "SRL Decoy Document #{index + 1}",
        collections: ["srl"]
      )
      relations << collection_relation(
        "spine", "edition:srl:12", "document:#{doc_id}",
        order: index + 1, role: "member"
      )
      section_id = "section:#{doc_id}:sec-1"
      nodes << smol_node(
        section_id, "section", "SRL Decoy Section #{index + 1}",
        collections: ["srl"]
      )
      relations << collection_relation(
        "contains", "document:#{doc_id}", section_id,
        order: 1, role: "section"
      )
    end
    3.times do |schema_index|
      schema_id = "schema:srl-decoy_#{schema_index}"
      nodes << smol_node(
        schema_id, "schema", "srl_decoy_#{schema_index}",
        collections: ["srl"]
      )
      relations << collection_relation(
        "contains", "document:srl-decoy-1", schema_id,
        order: schema_index + 1, role: "schema"
      )
      concept_id = "concept:srl-decoy_#{schema_index}.entity_0"
      nodes << smol_node(
        concept_id, "concept", "decoy_entity_#{schema_index}",
        collections: ["srl"], metadata: { "concept_type" => "entity" }
      )
      relations << collection_relation(
        "contains", schema_id, concept_id, order: 1, role: "concept"
      )
    end
    relations << collection_relation(
      "references-schema-entity", "document:iso-10303-41",
      "schema:srl-decoy_0", role: "declared-schema"
    )

    collection::Graph.new(
      schema_version: "1",
      metadata: {
        "collections" => [
          { "name" => "smol", "title" => "ISO 10303 SMOL" },
          { "name" => "smrl", "title" => "ISO 10303 SMRL" },
          { "name" => "srl", "title" => "ISO 10303 SRL" },
        ],
      },
      nodes: nodes,
      relations: relations,
    )
  end

  def smol_config_hash
    views = {
      "smol-documents" => { "kind" => "document" },
      "smol-sections" => { "kind" => "section" },
      "smol-schemas" => { "kind" => "schema" },
      "smol-concepts" => {
        "kind" => "concept",
        "metadata" => { "concept_type" => "entity" },
      },
    }
    layouts = [
      {
        "name" => "smol-site-spa",
        "strategy" => "one-entry-per-route",
        "path_template" => "{kind}/{slug}/index.html",
      },
      {
        "name" => "smol-site-static",
        "strategy" => "one-entry-per-file",
        "path_template" => "{kind}/{slug}.html",
      },
    ]
    outputs = []
    kind_names = %w[spa static]
    views.each_key do |view_name|
      stem = view_name.sub("smol-", "")
      kind_names.each do |kind|
        outputs << {
          "name" => "smol-#{stem}-site-#{kind}",
          "kind" => "site-#{kind}",
          "view" => view_name,
          "layout" => "smol-site-#{kind}",
          "profile" => "smol-site-profile",
          "destination" => kind == "spa" ? "_site/smol" : "_site-static/smol",
        }
      end
    end
    {
      "schema_version" => "1",
      "sources" => [{
        "name" => "smol-manifest",
        "adapter" => "metanorma-collection-manifest",
        "root" => ".",
        "options" => { "manifest" => "metanorma-smol.yml" },
      }],
      "collection" => "smol",
      "edition" => "12",
      "variants" => { "edition" => "12", "language" => "en" },
      "views" => views.map do |name, query|
        { "name" => name, "query" => query }
      end,
      "layouts" => layouts,
      "profiles" => [{
        "name" => "smol-site-profile", "kind" => "site", "version" => "1"
      }],
      "outputs" => outputs,
      "site" => {
        "base_path" => "/smol",
        "routing_policy" => {
          "html_extension_style" => "default", "trailing_slash" => false
        },
        "metadata" => {
          "collection" => "smol",
          "title" => "ISO 10303 in Metanorma (SMOL)",
        },
      },
      "strict" => false,
    }
  end

  def write_smol_repository(root, graph: smol_graph)
    FileUtils.mkdir_p(File.join(root, "collection-graph", "config"))
    FileUtils.mkdir_p(File.join(root, "model"))
    File.write(File.join(root, "metanorma-smol.yml"), "collection: smol\n")
    File.write(File.join(root, "model", "collection-graph.json"),
               graph.to_json)
    config_path = File.join(root, "collection-graph", "config", "smol.yml")
    File.write(config_path, YAML.dump(smol_config_hash))
    config_path
  end

  describe "ISO-shaped graph loading" do
    def iso_graph_document
      graph = collection::Graph.new(
        schema_version: "1",
        metadata: { "collections" => [{ "name" => "smol" }] },
        nodes: [
          collection_node(
            "document:iso-10303-41", "document", "ISO 10303-41",
            canonical: "urn:iso:std:iso:10303:-41:ed-8:en",
            aliases: ["iso-10303-41", "documents/iso-10303-41"],
            content_hash: "sha256:doc41",
            variant: collection_variant(edition: "8", language: "en"),
            metadata: {
              "collections" => ["smol"], "partnumber" => "41",
              "doctype" => "international-standard"
            },
            payload: payload_for("metanorma-document",
                                 "documents/iso-10303-41",
                                 "application/vnd.metanorma+adoc"),
            source_bindings: [
              collection::SourceBinding.new(
                adapter: "directory-tree",
                root: ".",
                path: "documents/iso-10303-41/document.adoc",
                locator: "document",
                metadata: { "document" => "document:iso-10303-41" },
              ),
            ]
          ),
          collection_node(
            "schema:action_schema", "schema", "action_schema",
            canonical: "urn:iso:std:iso:10303:collection:schema:action_schema",
            aliases: ["action_schema"],
            content_hash: "sha256:schema",
            metadata: {
              "collections" => ["smol"], "schema_id" => "action_schema"
            },
            payload: payload_for("expressir",
                                 "schemas/action_schema.exp",
                                 "application/express")
          ),
        ],
        relations: [
          collection_relation(
            "contains", "document:iso-10303-41", "schema:action_schema",
            order: 1, role: "schema",
            metadata: { "schema_id" => "action_schema" }
          ),
        ],
      )
      JSON.parse(graph.to_json)
    end

    it "loads the ISO-shaped JSON document with identity, variant, metadata, payload and provenance" do
      Dir.mktmpdir("iso-graph") do |dir|
        path = File.join(dir, "collection-graph.json")
        File.write(path, JSON.pretty_generate(iso_graph_document))
        document = JSON.parse(File.read(path))
        expect(document.keys).to include("schema_version", "metadata",
                                         "nodes", "relations")
        node = document["nodes"].find do |item|
          item["id"] == "document:iso-10303-41"
        end
        expect(node.keys).to include("identity", "variant", "metadata",
                                     "payload", "source_bindings")

        result = collection::GraphLoader.load_file(path)
        expect(result).to be_valid
        expect(result.error_codes).to be_empty
        graph = result.graph
        expect(graph.schema_version).to eq("1")
        expect(graph.nodes.length).to eq(2)
        expect(graph.relations.map(&:type)).to eq(["contains"])

        loaded = graph.resolve("iso-10303-41")
        expect(loaded.id).to eq("document:iso-10303-41")
        expect(loaded.canonical_id).to eq("urn:iso:std:iso:10303:-41:ed-8:en")
        expect(loaded.aliases).to include("documents/iso-10303-41")
        expect(loaded.content_hash).to eq("sha256:doc41")
        expect(loaded.variant.edition).to eq("8")
        expect(loaded.variant.language).to eq("en")
        expect(loaded.metadata_value("collections")).to eq(["smol"])
        expect(loaded.metadata_value("partnumber")).to eq("41")
        expect(loaded.payload.family).to eq("metanorma-document")
        expect(loaded.payload.media_type)
          .to eq("application/vnd.metanorma+adoc")
        expect(loaded.payload.ref).to eq("documents/iso-10303-41")
        binding = loaded.source_bindings.first
        expect([binding.adapter, binding.root, binding.path,
                binding.locator]).to eq(
                  ["directory-tree", ".",
                   "documents/iso-10303-41/document.adoc", "document"],
                )
        expect(binding.metadata["document"]).to eq("document:iso-10303-41")

        relation = graph.relations.first
        expect([relation.type, relation.from, relation.to, relation.order,
                relation.role]).to eq(
                  ["contains", "document:iso-10303-41",
                   "schema:action_schema", 1, "schema"],
                )
        expect(relation.metadata["schema_id"]).to eq("action_schema")
      end
    end
  end

  describe "SMOL-like views, plan and build" do
    it "resolves the nested config source root and scopes views to SMOL" do
      Dir.mktmpdir("smol-repo") do |dir|
        config_path = write_smol_repository(dir)
        pipeline = pipeline_class.load(config_path: config_path)
        expect(pipeline.validate).to be_valid
        expect(pipeline.root).to eq(File.expand_path(dir))
        expect(pipeline.graph.nodes.length).to be > 660

        scope = collection::GraphScope.new(
          pipeline.graph,
          collection: pipeline.configuration.collection,
          edition: pipeline.configuration.edition,
        )
        expect(scope.nodes.group_by(&:kind).transform_values(&:size)).to eq(
          "publication" => 1, "edition" => 1, "document" => 3,
          "section" => 20, "schema" => 29, "concept" => 609
        )
        expected = {
          "smol-documents" => smol_document_count,
          "smol-sections" => smol_section_count,
          "smol-schemas" => smol_schema_count,
          "smol-concepts" => smol_concept_count,
        }
        expected.each do |view_name, count|
          view = pipeline.configuration.view(view_name)
          entries = view.entries(scope)
          expect(entries.length).to eq(count)
          expect(entries.map { |entry| entry.node.id })
            .not_to include(a_string_including("srl-decoy"))
          expect(view.validate(scope)).to be_valid
        end
        concept_entry = pipeline.configuration.view("smol-concepts")
          .entries(scope).first
        expect(concept_entry.node.metadata_value("concept_type")).to eq("entity")
        expect(concept_entry.ancestors.map(&:kind))
          .to eq(%w[publication edition document schema])
      end
    end

    it "plans every SMOL site output with SMOL-scoped counts" do
      Dir.mktmpdir("smol-plan") do |dir|
        config_path = write_smol_repository(dir)
        pipeline = pipeline_class.load(config_path: config_path)

        summary = pipeline.plan
        expect(summary).to be_valid
        expect(summary.diagnostics.map(&:code)).to be_empty
        expect(summary.outputs.length).to eq(8)
        expected = {
          "smol-documents" => smol_document_count,
          "smol-sections" => smol_section_count,
          "smol-schemas" => smol_schema_count,
          "smol-concepts" => smol_concept_count,
        }
        kind_names = %w[spa static]
        expected.each do |stem, count|
          kind_names.each do |kind|
            output = summary.output("smol-#{stem.sub('smol-', '')}-site-#{kind}")
            expect(output).not_to be_nil
            expect(output.status).to eq("planned")
            expect(output.entry_count).to eq(count)
            expect(output.route_count).to eq(count)
            expect(output.error_codes).to be_empty
            expect(output.routes).not_to include(a_string_including("srl"))
          end
        end
        documents = summary.output("smol-documents-site-static")
        expect(documents.routes).to contain_exactly(
          "/smol/document/document-iso-10303-41.html",
          "/smol/document/document-iso-10303-42.html",
          "/smol/document/document-iso-10303-43.html",
        )
        spa = summary.output("smol-documents-site-spa")
        expect(spa.routes).to contain_exactly(
          "/smol/document/document-iso-10303-41/index.html",
          "/smol/document/document-iso-10303-42/index.html",
          "/smol/document/document-iso-10303-43/index.html",
        )
      end
    end

    it "builds SMOL site outputs with content, navigation, cross-links and SPA/static parity" do
      Dir.mktmpdir("smol-build") do |dir|
        config_path = write_smol_repository(dir)
        pipeline = pipeline_class.load(config_path: config_path)
        snapshot = pipeline.graph.nodes.map do |node|
          [node.id, node.kind, node.title, JSON.generate(node.metadata)]
        end
        out = File.join(dir, "out")

        result = pipeline.build(destination_root: out)
        expect(result).to be_valid
        expect(result.error_codes).to be_empty
        expect(result.output("smol-documents-site-spa").entry_count)
          .to eq(smol_document_count)
        expect(result.output("smol-documents-site-static").route_count)
          .to eq(smol_document_count)
        expect(result.output("smol-schemas-site-static").entry_count)
          .to eq(smol_schema_count)
        expect(result.output("smol-concepts-site-spa").route_count)
          .to eq(smol_concept_count)

        files = result.files
        expect(files).not_to be_empty

        static_document = result.emit_result("smol-documents-site-static")
          .file("document/document-iso-10303-41.html")
        expect(static_document).not_to be_nil
        html = static_document.content
        expect(html).to include(
          "Industrial automation: Product data: Part 41",
          "ISO 10303 in Metanorma (SMOL)",
          'class="site-nav"',
          'class="breadcrumb"',
          "/smol/document/document-iso-10303-42.html",
          "/smol/schema/schema-schema-0.html",
        )
        expect(html).not_to include("SRL Decoy Document")

        spa_bundle_file = result.emit_result("smol-documents-site-spa")
          .file("site-bundle.json")
        expect(spa_bundle_file).not_to be_nil
        bundle = JSON.parse(spa_bundle_file.content)
        expect(bundle["routes"].map { |route| route["path"] })
          .to contain_exactly(
            "/smol/document/document-iso-10303-41/index.html",
            "/smol/document/document-iso-10303-42/index.html",
            "/smol/document/document-iso-10303-43/index.html",
          )
        route = bundle["routes"].first
        chunk = JSON.parse(
          result.emit_result("smol-documents-site-spa")
            .file(route["data_chunk"]).content,
        )
        entry = chunk["entries"].first
        expect(entry["title"]).to include("Part 41")
        expect(entry.dig("content", "html")).to include("entry-summary")
        expect(html).to include(entry.dig("content", "html"))
        schema_link = entry["links"].find do |link|
          link["type"] == "references-schema-entity"
        end
        expect(schema_link["route"])
          .to eq("/smol/schema/schema-schema-0/index.html")

        schema_static = result.emit_result("smol-schemas-site-static")
          .file("schema/schema-schema-0.html")
        expect(schema_static).not_to be_nil
        expect(schema_static.content).to include(
          'data-link-type="schema-reference"',
          "/smol/schema/schema-schema-1.html",
        )

        expect(pipeline.graph.nodes.map do |node|
          [node.id, node.kind, node.title, JSON.generate(node.metadata)]
        end).to eq(snapshot)
      end
    end

    it "accepts an explicit root and relative graph path" do
      Dir.mktmpdir("smol-explicit") do |dir|
        config_path = write_smol_repository(dir)
        pipeline = pipeline_class.load(
          config_path: config_path,
          graph_path: "model/collection-graph.json",
          root: dir,
        )
        expect(pipeline.validate).to be_valid
        expect(pipeline.root).to eq(File.expand_path(dir))
        summary = pipeline.plan(output: "smol-documents-site-spa")
        expect(summary).to be_valid
        expect(summary.output("smol-documents-site-spa").entry_count)
          .to eq(smol_document_count)
      end
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers, Metrics/AbcSize
