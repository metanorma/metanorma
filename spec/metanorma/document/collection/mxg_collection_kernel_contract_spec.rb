# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers

require "spec_helper"
require "fileutils"
require "json"
require "tmpdir"
require "yaml"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Shared-kernel contract for the metanorma/mxg runner (metanorma#2164).
#
# The MXG runner drives the shared collection kernel through its next-graph
# actions:
#
# * metanorma.compile-documents and metanorma.html call
#   `Metanorma::Compile#compile` with `extension_keys` (`%i[html xml]` or
#   `[:html]`), `output_dir`, `base_dir`, `novalid`, `agree_to_terms` and
#   `continue_without_fonts`, and rely on `<basename>.html` and
#   `<basename>.presentation.xml` being written beside each other;
# * metanorma.collection-graph produces a
#   `Metanorma::Document::Collection::Graph`;
# * metanorma.collection-site calls
#   `Collection::Pipeline.load(configuration:, graph:, root:,
#   builder_options: { payloads:, payload_roots: })`
#   and `.build(output:, destination_root:)` for `site-spa` / `site-static`,
#   with each leaf payload parsed through
#   `Mirror::Output::Pipeline::Steps::ParseXml#flavor_class(flavor)#from_xml`;
# * metanorma.collection-pdf calls the same pipeline with
#   `serializer_options: { stylesheet:, presentation_xmls:, renderer: }`
#   where `renderer` is a `Proc` receiving `route:`, `model:`, `sources:`
#   and `stylesheet:`.
#
# These specs pin those public call shapes with real temp files and real
# document models (no doubles), together with the shared seams the runner
# depends on: SourceCompiler, InputClosure, PresentationModelCache and
# Document::Site::StreamBuilder/BuildCache.
#
# Run the contract group alone:
#   bundle exec rspec --tag collection_kernel_contract
RSpec.describe "MXG collection kernel contract", :collection_kernel_contract do # rubocop:disable RSpec/DescribeClass
  let(:collection) { Metanorma::Document::Collection }

  let(:root) { File.realpath(Dir.mktmpdir("mxg-contract")) }

  after { FileUtils.rm_rf(root) }

  def write(relative, content)
    path = File.join(root, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    path
  end

  def source_doc(title: "Section 100 - General",
                 body: "Contract payload body.")
    <<~ADOC
      = #{title}
      :docnumber: 100
      :novalid:
      :no-isobib:
      :mn-document-class: generic

      [[scope]]
      == Scope

      #{body}
    ADOC
  end

  # The metanorma.html / metanorma.compile-documents compile call shape.
  def compile(src, out, extensions:)
    FileUtils.mkdir_p(out)
    compiler = Metanorma::Compile.new
    compiler.compile(
      src,
      extension_keys: extensions,
      output_dir: out,
      base_dir: File.dirname(src),
      novalid: true,
      agree_to_terms: true,
      continue_without_fonts: true,
    )
    compiler
  end

  def identity(canonical)
    collection::Identity.new(canonical: canonical)
  end

  # The graph spine the collection-graph processor builds: publication ->
  # part -> section leaf, the leaf carrying its payload reference.
  def collection_graph
    collection::Graph.new(
      nodes: collection_nodes, relations: collection_relations,
      metadata: { "collection" => "probe", "edition" => "1.0" }
    )
  end

  def collection_nodes
    [
      collection::InformationNode.new(
        id: "probe", kind: "publication", title: "Probe standard",
        identity: identity("urn:collection:probe")
      ),
      collection::InformationNode.new(
        id: "part-a", kind: "part", title: "Part A: General",
        identity: identity("urn:collection:probe:part:a")
      ),
      collection::InformationNode.new(
        id: "part-a-section-100-en", kind: "section",
        title: "Section 100 - General",
        identity: identity("urn:collection:probe:part:a:section:100"),
        payload: collection::PayloadReference.new(
          family: "metanorma-document", ref: "part-a/a-100",
          media_type: "application/vnd.metanorma+presentation+xml"
        )
      ),
    ]
  end

  def collection_relations
    [
      collection::Relation.new(
        type: "contains", from: "probe", to: "part-a", order: 1,
        role: "part"
      ),
      collection::Relation.new(
        type: "contains", from: "part-a", to: "part-a-section-100-en",
        order: 1, role: "section"
      ),
    ]
  end

  # The rendering configuration the collection-site and collection-pdf
  # processors load and hand to Pipeline.load.
  def write_rendering_configuration
    write("profile/site.yaml", <<~YAML)
      schema_version: 1
      title: Probe Site
      brand:
        name: Probe
    YAML
    write("profile/print.xsl", <<~XSL)
      <?xml version="1.0"?>
      <xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>
    XSL
    write("views.yaml", <<~YAML)
      schema_version: "1"
      collection: probe
      edition: "1.0"
      views:
        - name: site-pages
          query:
            predicates:
              - field: kind
                operator: in
                values: [publication, part, section, annex]
        - name: leaf-pages
          query:
            predicates:
              - field: kind
                operator: in
                values: [section, annex]
      layouts:
        - name: site-routes
          strategy: one-entry-per-route
          path_template: "{ancestor_path}/{slug}.html"
        - name: leaf-files
          strategy: one-entry-per-file
          path_template: "{ancestor_path}/{slug}.html"
        - name: edition-envelopes
          strategy: grouped
          group_by: root
          path_template: "editions/{group_slug}/complete-edition.pdf"
      profiles:
        - name: site-web
          kind: site
          version: "1"
          source: local
          options:
            file: profile/site.yaml
        - name: print-pdf
          kind: pdf
          version: "1"
          options:
            stylesheet: profile/print.xsl
      outputs:
        - name: site_spa
          kind: site-spa
          view: site-pages
          layout: site-routes
          profile: site-web
          destination: _site
        - name: site_static
          kind: site-static
          view: site-pages
          layout: leaf-files
          profile: site-web
          destination: _site-static
        - name: complete_edition
          kind: pdf
          view: leaf-pages
          layout: edition-envelopes
          profile: print-pdf
          destination: editions
      site:
        base_url: https://example.org/probe
        metadata:
          title: Probe standard
    YAML
  end

  # Loads a leaf's presentation XML the way the MXG collection actions do:
  # the flavor attribute picks the document model class, and a section leaf
  # carries the document's sections while a whole-document leaf carries the
  # root.
  def leaf_payload(xml_path, sections: true)
    text = File.read(xml_path)
    flavor = text[/\bflavor="([^"]+)"/, 1] || "standoc"
    step = Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
    model = step.flavor_class(flavor).from_xml(text)
    if sections && model.respond_to?(:sections) && model.sections
      model.sections
    else
      model
    end
  end

  def source_compiler_result(graph:, compile_dir:, cache:, toolchain:)
    collection::SourceCompiler.new(
      graph: graph, compile_dir: compile_dir, nodes: graph.nodes,
      model_cache: cache, toolchain: toolchain
    ).compile
  end

  describe "metanorma.compile-documents / metanorma.html" do
    it "compiles a source set to HTML and presentation XML" do
      write("parts/part-a/sections/scope.adoc", <<~ADOC)
        [[scope]]
        == Scope

        Contract payload body.
      ADOC
      src = write("parts/part-a/a-100.adoc", <<~ADOC)
        = Section 100 - General
        :docnumber: 100
        :novalid:
        :no-isobib:
        :mn-document-class: generic

        include::sections/scope.adoc[]
      ADOC
      out = File.join(root, "compiled", "part-a")

      # The metanorma.compile-documents call shape.
      compiler = compile(src, out, extensions: %i[html xml])

      expect(compiler.errors).to be_empty
      html = File.join(out, "a-100.html")
      xml = File.join(out, "a-100.presentation.xml")
      expect(File.file?(html)).to be(true)
      expect(File.file?(xml)).to be(true)
      expect(File.read(html)).to include("Contract payload body.")
      expect(File.read(xml)).to include("Contract payload body.")
      expect(File.read(xml)).to match(/\bflavor="generic"/)
    end

    it "compiles a single document to HTML only (metanorma.html)" do
      src = write("doc.adoc", source_doc(body: "Standalone HTML body."))
      out = File.join(root, "html-out")

      # The metanorma.html call shape.
      compiler = compile(src, out, extensions: [:html])

      expect(compiler.errors).to be_empty
      html = File.join(out, "doc.html")
      expect(File.file?(html)).to be(true)
      expect(File.read(html)).to include("Standalone HTML body.")
    end
  end

  describe "metanorma.collection-graph and configuration loading" do
    it "round-trips the collection graph and plans the site outputs" do
      graph_file = write("graph.json", collection_graph.to_json)
      loaded = collection::GraphLoader.load_file(graph_file)

      expect(loaded.valid?).to be(true)
      expect(loaded.graph.nodes.map(&:id)).to eq(
        %w[probe part-a part-a-section-100-en],
      )
      leaf = loaded.graph.node_by_id("part-a-section-100-en")
      expect(leaf.payload.ref).to eq("part-a/a-100")
      expect(loaded.graph.relations.map { |r| [r.type, r.from, r.to] }).to eq(
        [
          ["contains", "probe", "part-a"],
          ["contains", "part-a", "part-a-section-100-en"],
        ],
      )

      config_file = write_rendering_configuration
      result = collection::ConfigurationLoader.load_file(config_file)
      expect(result.valid?).to be(true)
      config = result.configuration
      expect(config.collection).to eq("probe")
      expect(config.edition).to eq("1.0")
      expect(config.outputs.map(&:name)).to eq(
        %w[site_spa site_static complete_edition],
      )

      pipeline = collection::Pipeline.load(
        configuration: config, graph: loaded.graph, root: root,
      )
      summary = pipeline.plan(output: "site_spa")

      expect(summary.valid?).to be(true)
      expect(summary.error_codes).to be_empty
      site = summary.output("site_spa")
      expect(site.entry_count).to eq(3)
      expect(site.routes).to contain_exactly(
        "/probe.html",
        "/probe/part-a.html",
        "/probe/part-a/part-a-section-100-en.html",
      )
    end
  end

  describe "metanorma.collection-site" do
    it "builds site_spa and site_static from loaded leaf payloads" do
      src = write("parts/part-a/a-100.adoc", source_doc)
      out = File.join(root, "compiled", "part-a")
      compiler = compile(src, out, extensions: %i[html xml])
      expect(compiler.errors).to be_empty

      xml_path = File.join(out, "a-100.presentation.xml")
      payload = leaf_payload(xml_path, sections: true)
      expect(payload.to_xml).to include("Contract payload body.")
      config = collection::ConfigurationLoader
        .load_file(write_rendering_configuration)
        .configuration
      builder_options = {
        payloads: { "part-a/a-100" => payload },
        payload_roots: { "part-a/a-100" => out },
      }
      destination_root = File.join(root, "step")
      FileUtils.mkdir_p(destination_root)

      static = collection::Pipeline.load(
        configuration: config, graph: collection_graph, root: root,
        builder_options: builder_options
      ).build(output: "site_static", destination_root: destination_root)

      expect(static.valid?).to be(true)
      expect(static.errors).to be_empty
      expect(static.output("site_static").status).to eq("emitted")
      static_emit = static.emit_result("site_static")
      static_page = static_emit.files.find do |file|
        file.path.end_with?(".html") &&
          file.content.include?("Contract payload body.")
      end
      expect(static_page).not_to be_nil
      expect(File.directory?(File.join(destination_root, "_site-static")))
        .to be(true)

      site = collection::Pipeline.load(
        configuration: config, graph: collection_graph, root: root,
        builder_options: builder_options
      ).build(output: "site_spa", destination_root: destination_root)

      expect(site.valid?).to be(true)
      expect(site.errors).to be_empty
      expect(site.output("site_spa").status).to eq("emitted")
      emit = site.emit_result("site_spa")
      paths = emit.files.map(&:path)
      expect(paths).to include("index.html", "site-bundle.json")
      chunk = emit.files.find do |file|
        file.path.start_with?("data/") &&
          file.content.include?("Contract payload body.")
      end
      expect(chunk).not_to be_nil

      site_dir = File.join(destination_root, "_site")
      bundle = File.read(File.join(site_dir, "site-bundle.json"))
      expect(bundle).to include("Section 100 - General")
      expect(bundle).to include("probe/part-a/part-a-section-100-en.html")
      expect(File.file?(File.join(site_dir, chunk.path))).to be(true)
    end
  end

  describe "metanorma.collection-pdf" do
    it "renders the edition through the serializer renderer seam" do
      xml_path = write("compiled/a-100.presentation.xml", "<metanorma/>")
      config = collection::ConfigurationLoader
        .load_file(write_rendering_configuration)
        .configuration
      stylesheet = File.expand_path(
        config.profile("print-pdf").options["stylesheet"], root
      )
      expect(File.file?(stylesheet)).to be(true)
      seen = []
      renderer = lambda do |route:, model:, **options|
        seen << { route: route, model: model, options: options }
        "%PDF-1.4 contract edition"
      end
      destination_root = File.join(root, "step")
      FileUtils.mkdir_p(destination_root)

      result = collection::Pipeline.load(
        configuration: config, graph: collection_graph, root: root,
        serializer_options: {
          stylesheet: stylesheet,
          presentation_xmls: { "part-a/a-100" => xml_path },
          renderer: renderer,
        }
      ).build(output: "complete_edition",
              destination_root: destination_root)

      expect(result.valid?).to be(true)
      expect(result.errors).to be_empty
      expect(result.output("complete_edition").status).to eq("emitted")
      expect(seen.size).to eq(1)
      call = seen.first
      expect(call[:route].path).to eq("/editions/probe/complete-edition.pdf")
      entries = call[:model].entries_for_route(call[:route])
      expect(entries.map(&:id)).to eq(["part-a-section-100-en"])
      expect(call[:options][:sources]).to eq([xml_path])
      expect(call[:options][:stylesheet]).to eq(stylesheet)

      emit = result.emit_result("complete_edition")
      expect(emit.files.map(&:content)).to eq(["%PDF-1.4 contract edition"])
      written = File.join(
        destination_root, "editions", call[:route].file_path.to_s
      )
      expect(File.file?(written)).to be(true)
    end
  end

  describe "SourceCompiler, InputClosure and PresentationModelCache seams" do
    it "reuses cached presentation XML by input-closure digest" do
      part = write("part.adoc", "First included text.\n")
      src = write("doc.adoc", <<~ADOC)
        = Cached document
        :docnumber: 1
        :novalid:
        :no-isobib:
        :mn-document-class: generic

        include::part.adoc[]
      ADOC
      node = collection::InformationNode.new(
        id: "doc", kind: "document",
        payload: collection::PayloadReference.new(
          family: "metanorma-document", ref: "doc-ref",
        ),
        source_bindings: [
          collection::SourceBinding.new(root: root, path: "doc.adoc"),
        ]
      )
      graph = collection::Graph.new(nodes: [node])
      compile_dir = File.join(root, "compiled")
      cache = Metanorma::Core::PresentationModelCache.new
      toolchain = { "metanorma" => "contract" }

      first = source_compiler_result(graph: graph, compile_dir: compile_dir,
                                     cache: cache, toolchain: toolchain)
      expect(first.valid?).to be(true)
      expect(first.errors).to be_empty
      xml = first.compiled.first["presentation_xml"]
      expect(File.read(xml)).to include("First included text.")
      model = first.payloads["doc-ref"]
      expect(model).to be_a(Metanorma::Generic::Document::Root)
      expect(cache.stats).to eq(entries: 1, hits: 0, misses: 1)
      digest = File.read("#{xml}.input-closure").strip
      expect(digest).to match(/\A[0-9a-f]{16}\z/)
      mtime = File.mtime(xml)
      sleep 0.05

      second = source_compiler_result(graph: graph, compile_dir: compile_dir,
                                      cache: cache, toolchain: toolchain)
      expect(second.valid?).to be(true)
      expect(second.compiled.first["presentation_xml"]).to eq(xml)
      expect(second.payloads["doc-ref"]).to equal(model)
      expect(File.mtime(xml)).to eq(mtime)
      expect(File.read("#{xml}.input-closure").strip).to eq(digest)
      expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)

      options = { root: root, lockfile: false, toolchain: {} }
      closure = Metanorma::Collection::InputClosure.new(src, **options)
      expect(closure.files).to include(src, part)
      expect(closure).to be_complete
      before = closure.digest
      expect(before).to match(/\A[0-9a-f]{16}\z/)
      File.write(part, "Second included text.\n")
      changed_closure = Metanorma::Collection::InputClosure.new(src, **options)
      expect(changed_closure.digest).not_to eq(before)

      sleep 0.05
      third = source_compiler_result(graph: graph, compile_dir: compile_dir,
                                     cache: cache, toolchain: toolchain)
      expect(third.valid?).to be(true)
      changed = third.payloads["doc-ref"]
      expect(changed).not_to equal(model)
      expect(changed.to_xml).to include("Second included text.")
      expect(cache.stats).to eq(entries: 2, hits: 1, misses: 2)
    end
  end

  describe "Document::Site::StreamBuilder and BuildCache seams" do
    around do |example|
      epoch = ENV.fetch("SOURCE_DATE_EPOCH", nil)
      ENV["SOURCE_DATE_EPOCH"] = "0"
      example.run
    ensure
      ENV["SOURCE_DATE_EPOCH"] = epoch
    end

    it "persists build records keyed by content and verifies them" do
      dir = File.join(root, "build-cache")
      cache = Metanorma::Document::Site::BuildCache.new(dir)
      closure = Metanorma::Document::Site::BuildCache.key("member-1", "xml")
      expect(closure).to match(/\A[0-9a-f]{16}\z/)

      cache.write("index", "member-1", closure, { "pages" => 1 })
      expect(cache.read("index", "member-1", closure, "pages" => 1))
        .to include("pages" => 1, "closure" => closure)
      expect(cache.read("index", "member-1", closure, "pages" => 2))
        .to be_nil
      expect(cache.read("index", "member-1", "other", "pages" => 1))
        .to be_nil

      File.write(Dir[File.join(dir, "*.json")].first, "{broken")
      expect(cache.read("index", "member-1", closure)).to be_nil
    end

    it "reuses cached members across incremental to-site builds" do
      input = File.join(root, "input")
      write("input/documents/part-1/document.presentation.xml", <<~XML)
        <?xml version="1.0"?>
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
          <bibdata><title>Member</title></bibdata>
          <sections>
            <clause id="scope"><title>Scope</title><p>Stream body.</p></clause>
          </sections>
        </metanorma>
      XML
      output = File.join(root, "site")
      cache_dir = File.join(root, "site-cache")
      options = Metanorma::Document::CLI::ToSiteOptions.new(
        input: input, output: output, jobs: 1, cache_dir: cache_dir,
      )

      first = Metanorma::Document::Site::CollectionLoader.build(options)
      expect(first.failed?).to be(false)
      page = File.join(output, "part-1/clauses/1.html")
      expect(File.read(page)).to include("Stream body.")
      cache_files = Dir[File.join(cache_dir, "*.json")]
      expect(cache_files).not_to be_empty
      stamp = Time.at(1_000_000)
      Dir[File.join(output, "**", "*")].each do |path|
        File.utime(stamp, stamp, path) if File.file?(path)
      end

      second = Metanorma::Document::Site::CollectionLoader.build(options)

      expect(second.to_h).to eq(first.to_h)
      expect(File.mtime(page).to_i).to eq(1_000_000)
      expect(Dir[File.join(cache_dir, "*.json")]).not_to be_empty
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
