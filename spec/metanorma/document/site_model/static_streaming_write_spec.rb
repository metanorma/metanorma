# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe "StaticSerializer streaming write" do
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:bundle) { Metanorma::Document::SiteBundle }

  def model
    first = site_model::Route.new(
      path: "/a.html", file_path: "a.html", title: "A", kind: "document",
      entry_ids: ["entry-a"],
    )
    second = site_model::Route.new(
      path: "/b.html", file_path: "b.html", title: "B", kind: "document",
      entry_ids: ["entry-b"],
    )
    entries = [
      site_model::ViewEntry.new(
        id: "entry-a", route: "/a.html", title: "A", node_type: "document",
      ),
      site_model::ViewEntry.new(
        id: "entry-b", route: "/b.html", title: "B", node_type: "document",
      ),
    ]
    site_model.new(
      schema_version: site_model::SCHEMA_VERSION,
      contract_version: site_model::CONTRACT_VERSION,
      metadata: site_model::Metadata.new(
        title: "Demo", language: "en", direction: "ltr",
        start_route: "/a.html",
      ),
      routes: [first, second],
      view_entries: entries,
      redirects: [
        bundle::Redirect.new(
          from: "/legacy.html", to: "/a.html", status: 301, reason: "alias",
        ),
      ],
    )
  end

  def asset_files
    { "assets/extra.css" => "body { color: #333; }\n" }
  end

  it "streams the same files as emit, byte for byte, without retaining content" do
    Dir.mktmpdir("mxg-static-stream") do |dir|
      serializer = site_model::StaticSerializer.new(
        model, asset_files: asset_files,
      )
      emitted = serializer.emit
      expect(emitted).to be_valid
      expect(emitted.paths).to include(
        "a.html", "b.html", "index.html", "legacy.html", "sitemap.xml",
        "robots.txt", "asset-manifest.json", "404.html",
        "assets/site.css", "assets/extra.css",
      )

      destination = File.join(dir, "site")
      written = site_model::StaticSerializer.new(
        model, asset_files: asset_files,
      ).write(destination)
      expect(written).to be_valid
      expect(written.diagnostics.map(&:code))
        .to eq(emitted.diagnostics.map(&:code))
      expect(written.paths).to eq(emitted.paths)
      # the streaming result carries lightweight metadata, not content
      expect(written.files.map(&:content)).to all(be_nil)
      expect(written.files.map(&:checksum))
        .to eq(emitted.files.map(&:checksum))

      emitted.files.each do |file|
        path = File.join(destination, file.path)
        expect(File.file?(path)).to be(true), file.path
        expect(File.binread(path)).to eq(file.content.to_s.b), file.path
      end
      on_disk = Dir.glob(File.join(destination, "**", "*"))
                    .select { |path| File.file?(path) }
                    .map { |path| path.delete_prefix("#{destination}/") }
                    .sort
      expect(on_disk).to eq(emitted.paths.sort)
    end
  end

  it "emits default Open Graph metadata without a social profile" do
    m = model
    m.metadata.base_url = "https://example.test"
    m.routes.each do |route|
      route.canonical_url = "https://example.test#{route.path}"
    end
    emitted = site_model::StaticSerializer.new(
      m, asset_files: asset_files,
    ).emit
    expect(emitted).to be_valid
    page = emitted.file("a.html").content

    expect(page).to include('<meta property="og:type" content="website">')
    expect(page).to include('<meta property="og:title" content="Demo">')
    expect(page).to include(
      '<meta property="og:url" content="https://example.test/a.html">',
    )
  end

  it "renders and writes each route before rendering the next (lazy order)" do
    Dir.mktmpdir("mxg-static-stream-order") do |dir|
      destination = File.join(dir, "site")
      recording = Class.new(site_model::StaticSerializer) do
        attr_reader :rendered_routes, :previous_written_during_render

        def initialize(model, destination:, **options)
          super(model, **options)
          @stream_destination = destination
          @rendered_routes = []
          @previous_written_during_render = []
        end

        private

        def render_route(route)
          unless @rendered_routes.empty?
            first = @rendered_routes.first
            @previous_written_during_render << File.file?(
              File.join(@stream_destination, first)
            )
          end
          @rendered_routes << route.file_path
          super
        end
      end
      serializer = recording.new(
        model, destination: destination, asset_files: asset_files,
      )
      result = serializer.write(destination)
      expect(result).to be_valid
      expect(serializer.rendered_routes).to eq(%w[a.html b.html])
      expect(serializer.previous_written_during_render).to eq([true])
    end
  end
  it "streams the static output through the collection pipeline write: true path" do
    Dir.mktmpdir("mxg-static-stream-pipeline") do |dir|
      collection = Metanorma::Document::Collection
      config = File.join(dir, "rendering.yml")
      File.write(config, <<~YAML)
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
            kind: site-static
            view: documents
            layout: pages
            profile: site-profile
            destination: _site
      YAML
      graph = collection::Graph.new(
        nodes: [
          collection::InformationNode.new(
            id: "document-doc-1", kind: "document", title: "Doc 1",
            identity: collection::Identity.new(canonical: "urn:demo:1"),
          ),
        ],
      )
      graph_file = File.join(dir, "collection-graph.json")
      File.write(graph_file, graph.to_json)
      pipeline = collection::Pipeline.load(
        config_path: config, graph_path: graph_file,
      )
      destination_root = File.join(dir, "out")
      result = pipeline.build(output: "site", destination_root: destination_root)
      expect(result).to be_valid
      summary = result.output("site")
      expect(summary.status).to eq("emitted")
      expect(summary.files).to include("document-doc-1.html", "sitemap.xml")
      expect(summary.file_count).to eq(summary.files.length)

      emit_result = result.emit_result("site")
      expect(emit_result).not_to be_nil
      expect(emit_result.paths).to eq(summary.files)
      expect(emit_result.files.map(&:content)).to all(be_nil)
      summary.files.each do |relative|
        expect(File.file?(File.join(destination_root, "_site", relative)))
          .to be(true), relative
      end
    end
  end
end

RSpec.describe "FileWriter streaming" do
  let(:site_model) { Metanorma::Document::SiteModel }

  it "writes a lazy enumerator without materializing it" do
    Dir.mktmpdir("mxg-file-writer-stream") do |dir|
      yielded = []
      files = Enumerator.new do |yielder|
        yielded << :first
        yielder << site_model::EmittedFile.new(
          path: "nested/a.txt", content: "A\n",
        )
        yielded << :second
        yielder << site_model::EmittedFile.new(
          path: "nested/b.txt", content: "B\n",
        )
      end
      root = site_model::FileWriter.write(files, dir)
      expect(root).to eq(File.expand_path(dir))
      expect(yielded).to eq(%i[first second])
      expect(File.binread(File.join(dir, "nested", "a.txt"))).to eq("A\n")
      expect(File.binread(File.join(dir, "nested", "b.txt"))).to eq("B\n")
    end
  end

  it "stops at the failing file of a lazy enumerator" do
    Dir.mktmpdir("mxg-file-writer-stream-error") do |dir|
      yielded = []
      files = Enumerator.new do |yielder|
        yielded << :first
        yielder << site_model::EmittedFile.new(path: "a.txt", content: "A\n")
        yielded << :explode
        raise "boom"
      end
      expect do
        site_model::FileWriter.write(files, dir)
      end.to raise_error("boom")
      expect(yielded).to eq(%i[first explode])
      expect(File.binread(File.join(dir, "a.txt"))).to eq("A\n")
      expect(File.file?(File.join(dir, "b.txt"))).to be(false)
    end
  end
end
