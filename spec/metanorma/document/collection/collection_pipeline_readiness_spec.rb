# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "json"
require "tmpdir"
require "yaml"

RSpec.describe "Collection pipeline readiness" do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model) { Metanorma::Document::SiteModel }

  def write_file(dir, relative, content)
    path = File.join(dir, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  def document_node(id, title, ref: nil)
    collection::InformationNode.new(
      id: id,
      kind: "document",
      title: title,
      identity: collection::Identity.new(
        canonical: "urn:demo:#{id}",
        content_hash: "sha256:#{id}",
      ),
      payload: ref && collection::PayloadReference.new(
        family: "metanorma-document", ref: ref,
      ),
    )
  end

  def pipeline_configuration(output_kind: "document", destination: "out")
    collection::RenderingConfiguration.new(
      collection: "probe",
      views: [
        collection::View.new(
          name: "documents",
          query: collection::NodeQuery.new(kind: "document"),
        ),
      ],
      layouts: [
        collection::OutputLayout.new(
          name: "doc-model",
          strategy: "one-entry-per-file",
          path_template: "documents/{slug}/document.xml",
        ),
      ],
      profiles: [
        collection::ProfileReference.new(
          name: "doc-profile", kind: "document", version: "1",
        ),
      ],
      outputs: [
        collection::OutputConfig.new(
          name: "doc_model", kind: output_kind, view: "documents",
          layout: "doc-model", profile: "doc-profile",
          destination: destination,
        ),
      ],
    )
  end

  describe "MetanormaManifestBuilder identity slugs" do
    it "gives unique path-derived ids to colliding same-directory and " \
       "year-directory sources" do
      Dir.mktmpdir("manifest-slugs") do |dir|
        write_file(dir, "metanorma.yml", <<~YAML)
          metanorma:
            source:
              files:
                - sources/guide/document-en.adoc
                - sources/guide/document-fr.adoc
                - sources/mep-a/2019/document-en.adoc
                - sources/mep-b/2019/document-en.adoc
          YAML
        write_file(dir, "sources/guide/document-en.adoc",
                   "= Guide\n:language: en\n")
        write_file(dir, "sources/guide/document-fr.adoc",
                   "= Guide\n:language: fr\n")
        write_file(dir, "sources/mep-a/2019/document-en.adoc",
                   "= MEP A\n:language: en\n")
        write_file(dir, "sources/mep-b/2019/document-en.adoc",
                   "= MEP B\n:language: en\n")

        result = collection::ManifestAdapter.new(
          root: dir, options: { "manifest" => "metanorma.yml" },
        ).materialize
        expect(result.valid?).to be(true)
        docs = result.graph.nodes.select { |n| n.kind == "document" }
        expect(docs.map(&:id)).to contain_exactly(
          "document-guide-en",
          "document-guide-fr",
          "document-mep-a-2019",
          "document-mep-b-2019",
        )
      end
    end

    it "models same-directory language pairs as shared-identity variants" do
      Dir.mktmpdir("manifest-variants") do |dir|
        write_file(dir, "metanorma.yml", <<~YAML)
          metanorma:
            source:
              files:
                - sources/guide/document-en.adoc
                - sources/guide/document-fr.adoc
          YAML
        write_file(dir, "sources/guide/document-en.adoc",
                   "= Guide\n:language: en\n")
        write_file(dir, "sources/guide/document-fr.adoc",
                   "= Guide\n:language: fr\n")

        result = collection::ManifestAdapter.new(
          root: dir, options: { "manifest" => "metanorma.yml" },
        ).materialize
        expect(result.valid?).to be(true)
        docs = result.graph.nodes.select { |n| n.kind == "document" }
        expect(docs.map(&:canonical_id).uniq).to eq(
          ["urn:metanorma:document:guide"],
        )
        expect(docs.map { |n| n.variant_scope.language })
          .to contain_exactly("en", "fr")
        expect(docs.map { |n| n.variant_scope.locale })
          .to contain_exactly("en", "fr")
      end
    end
  end

  describe "legacy collection.yml lowering" do
    it "lowers member documents and collection metadata" do
      Dir.mktmpdir("legacy-collection") do |dir|
        write_file(dir, "metanorma.yml", <<~YAML)
          metanorma:
            source:
              files:
                - sources/coll/collection.yml
          YAML
        write_file(dir, "sources/coll/collection.yml", <<~YAML)
          directives:
            - documents-inline
          bibdata:
            title:
              - language: en
                content: Probe Publication
            docid:
              type: probe
              id: PROBE-1
            edition: "2"
            type: standard
          coverpage: cover.html
          output_folder: out
          format:
            - xml
            - html
          manifest:
            level: brochure
            title: Probe Brochure
            sectionsplit: true
            docref:
              - file: doc-en.adoc
                identifier: probe-en
              - file: doc-fr.adoc
                identifier: probe-fr
          prefatory-content: |
            Preface text.
          final-content: |
            Final text.
        YAML
        write_file(dir, "sources/coll/doc-en.adoc",
                   "= Probe\n:language: en\n")
        write_file(dir, "sources/coll/doc-fr.adoc",
                   "= Probe\n:language: fr\n")

        result = collection::ManifestAdapter.new(
          root: dir, options: { "manifest" => "metanorma.yml" },
        ).materialize
        expect(result.valid?).to be(true)
        docs = result.graph.nodes.select { |n| n.kind == "document" }
        expect(docs.map(&:id)).to contain_exactly(
          "document-coll-en", "document-coll-fr",
        )
        expect(docs.map(&:canonical_id).uniq).to eq(
          ["urn:metanorma:document:coll"],
        )
        expect(docs.map { |n| n.metadata_value("identifier") })
          .to contain_exactly("probe-en", "probe-fr")
        part = result.graph.nodes.find { |n| n.kind == "part" }
        expect(part.metadata_value("legacy_manifest"))
          .to eq("sources/coll/collection.yml")
        expect(part.metadata_value("coverpage"))
          .to eq("sources/coll/cover.html")
        expect(part.metadata_value("bibdata").dig("docid", "id"))
          .to eq("PROBE-1")
        expect(part.metadata_value("prefatory_content"))
          .to include("Preface text.")
        expect(part.metadata_value("final_content"))
          .to include("Final text.")
        expect(part.metadata_value("formats")).to eq(%w[xml html])
        expect(part.metadata_value("sectionsplit")).to be(true)
      end
    end

    it "skips nested collection manifests and attachment leaves" do
      Dir.mktmpdir("legacy-nested") do |dir|
        write_file(dir, "metanorma.yml", <<~YAML)
          metanorma:
            source:
              files:
                - sources/coll/collection.yml
          YAML
        write_file(dir, "sources/coll/collection.yml", <<~YAML)
          manifest:
            docref:
              - file: nested/collection.yml
        YAML
        write_file(dir, "sources/coll/nested/collection.yml", <<~YAML)
          manifest:
            docref:
              - level: document
                docref:
                  - fileref: document.adoc
              - level: attachments
                docref:
                  - fileref: schema.exp
                    attachment: true
        YAML
        write_file(dir, "sources/coll/nested/document.adoc",
                   "= Nested\n:language: en\n")
        write_file(dir, "sources/coll/nested/schema.exp", "SCHEMA;")

        result = collection::ManifestAdapter.new(
          root: dir, options: { "manifest" => "metanorma.yml" },
        ).materialize
        expect(result.valid?).to be(true)
        docs = result.graph.nodes.select { |n| n.kind == "document" }
        expect(docs.map(&:id)).to eq(["document-nested"])
        expect(docs.first.source_bindings.map(&:path))
          .to eq(["sources/coll/nested/document.adoc"])
      end
    end

    it "reports non-AsciiDoc, non-collection sources instead of dropping " \
       "them silently" do
      Dir.mktmpdir("legacy-warning") do |dir|
        write_file(dir, "metanorma.yml", <<~YAML)
          metanorma:
            source:
              files:
                - README.txt
          YAML
        write_file(dir, "README.txt", "notes\n")

        result = collection::ManifestAdapter.new(
          root: dir, options: { "manifest" => "metanorma.yml" },
        ).materialize
        warning = result.diagnostics.find do |item|
          item.code == "unsupported_source_file"
        end
        expect(warning).not_to be_nil
        expect(warning.severity).to eq("warning")
      end
    end
  end

  describe "output kind validation" do
    it "reports unsupported output kinds from collection validate" do
      pipeline = collection::Pipeline.new(
        configuration: pipeline_configuration(output_kind: "bogus"),
        graph: collection::Graph.new(
          nodes: [document_node("doc-1", "Doc")],
        ),
        root: Dir.pwd,
      )
      expect(pipeline.validate.error_codes)
        .to include("unsupported_output_kind")
    end
  end

  describe "start route validation" do
    def build_site_model(start_route, **options)
      graph = collection::Graph.new(
        nodes: [document_node("doc-1", "Doc")],
      )
      view = collection::View.new(
        name: "documents",
        query: collection::NodeQuery.new(kind: "document"),
      )
      layout = collection::OutputLayout.new(
        name: "pages", strategy: "one-entry-per-file",
        path_template: "{slug}.html",
      )
      site = collection::SiteSettings.new(
        base_path: "/base", start_route: start_route,
      )
      site_model.build(
        graph: graph, view: view, layout: layout, site: site, **options,
      )
    end

    it "accepts a start route that already carries the base path" do
      model = build_site_model("/base/doc-1.html")
      expect(model.error_codes).not_to include("unresolved_start_route")
      expect(model.metadata.start_route).to eq("/base/doc-1.html")
    end

    it "can disable start route validation for non-site outputs" do
      validated = build_site_model("/missing/index.html")
      expect(validated.error_codes).to include("unresolved_start_route")

      skipped = build_site_model("/missing/index.html",
                                 validate_start_route: false)
      expect(skipped.error_codes).not_to include("unresolved_start_route")
    end
  end

  describe "document output serializer" do
    def document_site_model
      graph = collection::Graph.new(
        nodes: [document_node("doc-1", "Doc", ref: "doc-1.adoc")],
      )
      view = collection::View.new(
        name: "documents",
        query: collection::NodeQuery.new(kind: "document"),
      )
      layout = collection::OutputLayout.new(
        name: "doc-model", strategy: "one-entry-per-file",
        path_template: "documents/{slug}/document.xml",
      )
      site_model.build(
        graph: graph, view: view, layout: layout,
        content_fallback: true,
        payloads: {
          "doc-1.adoc" => site_model::Content.new(
            media_type: "text/html", html: "<p>Doc</p>", text: "Doc",
          ),
        },
      )
    end

    it "emits the compiled presentation XML per route" do
      Dir.mktmpdir("document-model") do |dir|
        xml = File.join(dir, "doc-1.presentation.xml")
        File.write(xml, "<metanorma><sections/></metanorma>")
        model = document_site_model
        result = site_model::DocumentSerializer.new(
          model, presentation_xmls: { "doc-1.adoc" => xml },
        ).emit
        expect(result.valid?).to be(true)
        file = result.file("documents/doc-1/document.xml")
        expect(file).not_to be_nil
        expect(file.content).to eq("<metanorma><sections/></metanorma>")
      end
    end

    it "warns instead of failing when no compiled XML is available" do
      result = site_model::DocumentSerializer.new(document_site_model).emit
      expect(result.valid?).to be(true)
      expect(result.files).to be_empty
      expect(result.error_codes).to be_empty
      expect(result.diagnostics.map(&:code))
        .to include("missing_document_model_source")
    end
  end

  describe "collection --graph option" do
    it "loads a serialized graph instead of materializing sources" do
      Dir.mktmpdir("collection-graph-option") do |dir|
        config = write_file(dir, "rendering.yml", <<~YAML)
          schema_version: "1"
          sources: []
          collection: probe
          views:
            - name: documents
              query:
                kind: document
          layouts:
            - name: pages
              strategy: one-entry-per-file
              path_template: "{slug}.html"
          profiles:
            - name: site-profile
              kind: site
              version: "1"
          outputs:
            - name: site
              kind: site-spa
              view: documents
              layout: pages
              profile: site-profile
              destination: _site
        YAML
        graph = collection::Graph.new(
          nodes: [document_node("doc-1", "Doc")],
        )
        graph_file = write_file(dir, "collection-graph.json", graph.to_json)
        report_file = File.join(dir, "report.json")

        status = Metanorma::Document::CLI.collection(
          ["validate", "--config", config, "--graph", graph_file,
           "--report", report_file],
        )
        expect(status).to eq(0)
        report = JSON.parse(File.read(report_file))
        expect(report["valid"]).to be(true)
        expect(Array(report["diagnostics"]).map { |d| d["code"] })
          .not_to include("missing_graph_document")
      end
    end
  end

  describe "compile scoping" do
    it "compiles only the documents selected by the requested outputs" do
      Dir.mktmpdir("compile-scope") do |dir|
        config = write_file(dir, "rendering.yml", <<~YAML)
          schema_version: "1"
          sources: []
          collection: probe
          views:
            - name: one
              query:
                kind: document
                ids:
                  - document-doc-a
          layouts:
            - name: pages
              strategy: one-entry-per-file
              path_template: "{slug}.html"
          profiles:
            - name: site-profile
              kind: site
              version: "1"
          outputs:
            - name: site
              kind: site-spa
              view: one
              layout: pages
              profile: site-profile
              destination: _site
        YAML
        nodes = %w[doc-a doc-b].map do |name|
          collection::InformationNode.new(
            id: "document-#{name}",
            kind: "document",
            title: name,
            identity: collection::Identity.new(
              canonical: "urn:demo:#{name}",
            ),
            source_bindings: [
              collection::SourceBinding.new(
                adapter: "manifest",
                root: dir,
                path: "missing/#{name}.adoc",
              ),
            ],
          )
        end
        graph = collection::Graph.new(nodes: nodes)
        graph_file = write_file(dir, "collection-graph.json", graph.to_json)

        pipeline = collection::Pipeline.load(
          config_path: config,
          graph_path: graph_file,
          compile: true,
          compile_dir: File.join(dir, "compiled"),
        )
        summary = pipeline.plan(output: "site")
        subjects = summary.diagnostics.map(&:subject)
        expect(subjects.join(" ")).to include("doc-a.adoc")
        expect(subjects.join(" ")).not_to include("doc-b.adoc")
      end
    end
  end
end
