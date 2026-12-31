# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "json"
require "tmpdir"

module SliceSiteSpecModels
  class Image < Lutaml::Model::Serializable
    attribute :source, :string
    attribute :alt, :string
    attribute :inline_svg, :string
  end

  class Clause < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :title, :string
    attribute :image, Image
  end

  class Section < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :number, :string
    attribute :title, :string
    attribute :clause, Clause, collection: true
  end

  class Sections < Lutaml::Model::Serializable
    attribute :clause, Section, collection: true
  end

  class Root < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :title, :string
    attribute :bibdata, :string
    attribute :sections, Sections
  end

  class Renderer
    attr_accessor :document, :link_resolver, :theme, :citation_localities

    def render(model, level: 1)
      html = %(<div id="#{model.id}"><h1>#{model.title}</h1>)
      if model.is_a?(SliceSiteSpecModels::Clause) && model.image
        html += %(<img src="#{model.image.source}" alt="#{model.image.alt}">)
      end
      "#{html}</div>"
    end

    def render_footnotes_section
      ""
    end

    def generate_body(model, theme: nil)
      render(model)
    end
  end
end

RSpec.describe "Metanorma::Document::SiteModel sliced static writes" do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:dir) { Dir.mktmpdir("slice-site") }

  after { FileUtils.remove_entry(dir) }

  def node(id:, kind:, title:, payload_ref: nil, anchor: nil)
    metadata = {}
    metadata["anchor"] = anchor if anchor
    collection::InformationNode.new(
      id: id, kind: kind, title: title,
      identity: collection::Identity.new(canonical: "urn:demo:#{id}"),
      payload: payload_ref && collection::PayloadReference.new(
        family: "document", ref: payload_ref,
      ),
      metadata: metadata,
    )
  end

  def graph(missing_clause: false)
    publication = node(id: "pub-en", kind: "publication", title: "Demo Collection")
    part_a = node(id: "part-a-en", kind: "part", title: "Part A",
                  payload_ref: "part-a/a-100")
    part_b = node(id: "part-b-en", kind: "part", title: "Part B",
                  payload_ref: "part-b/b-100")
    clause_a = node(id: "part-a-en-clause-a-1", kind: "clause",
                    title: "A-1 Purpose", anchor: "A-1")
    clause_b = node(id: "part-b-en-clause-b-1", kind: "clause",
                    title: "B-1 Purpose", anchor: "B-1")
    nodes = [publication, part_a, part_b, clause_a, clause_b]
    relations = [
      collection::Relation.new(type: "contains", from: publication.id,
                               to: part_a.id, order: 1, role: "part"),
      collection::Relation.new(type: "contains", from: publication.id,
                               to: part_b.id, order: 2, role: "part"),
      collection::Relation.new(type: "contains", from: part_a.id,
                               to: clause_a.id, order: 1, role: "clause"),
      collection::Relation.new(type: "contains", from: part_b.id,
                               to: clause_b.id, order: 1, role: "clause"),
    ]
    if missing_clause
      missing = node(id: "part-a-en-clause-z-999", kind: "clause",
                     title: "Z-999 Missing", anchor: "Z-999")
      nodes << missing
      relations << collection::Relation.new(
        type: "contains", from: part_a.id, to: missing.id, order: 2,
        role: "clause",
      )
    end
    collection::Graph.new(nodes: nodes, relations: relations)
  end

  def root_model(part:, clause:, with_image: false, missing_clause: false)
    clauses = [
      SliceSiteSpecModels::Clause.new(
        id: clause, anchor: clause, title: "#{clause} Purpose",
        image: (SliceSiteSpecModels::Image.new(
          source: "images/pic.png", alt: "#{part} diagram", inline_svg: "",
        ) if with_image),
      ),
    ]
    clauses << SliceSiteSpecModels::Clause.new(
      id: "Z-999", anchor: "Z-999", title: "Z-999 Missing",
    ) if missing_clause
    SliceSiteSpecModels::Root.new(
      id: "_#{part}_document", title: "Part #{part} document",
      bibdata: "bib",
      sections: SliceSiteSpecModels::Sections.new(
        clause: [
          SliceSiteSpecModels::Section.new(
            id: "_section_100_general", anchor: "_section_100_general",
            number: "100", title: "General", clause: clauses,
          ),
        ],
      ),
    )
  end

  def build_model(payloads:, slice_payloads: nil, payload_roots: {},
                  with_image: false, missing_clause: false)
    view = collection::View.new(
      name: "pages",
      query: collection::NodeQuery.new(
        predicates: [collection::Predicate.new(
          field: "kind", operator: "in",
          values: %w[publication part clause],
        )],
      ),
    )
    layout = collection::OutputLayout.new(
      name: "routes", strategy: "one-entry-per-route",
      path_template: "{ancestor_path}/{slug}.html",
    )
    options = {
      graph: graph(missing_clause: missing_clause), view: view,
      layout: layout, payloads: payloads, payload_roots: payload_roots,
      content_renderer_class: SliceSiteSpecModels::Renderer,
    }
    options[:slice_payloads] = slice_payloads unless slice_payloads.nil?
    site_model.build(**options)
  end

  def build_full(with_image: false, with_roots: {})
    build_model(
      payloads: {
        "part-a/a-100" => root_model(part: "a", clause: "A-1",
                                     with_image: with_image),
        "part-b/b-100" => root_model(part: "b", clause: "B-1",
                                     with_image: with_image),
      },
      payload_roots: with_roots,
      with_image: with_image,
    )
  end

  def build_slice(key, with_image: false, with_roots: {})
    part = key.start_with?("part-a") ? "a" : "b"
    clause = part == "a" ? "A-1" : "B-1"
    build_model(
      payloads: {
        key => root_model(part: part, clause: clause,
                          with_image: with_image),
      },
      payload_roots: with_roots,
      slice_payloads: [key],
      with_image: with_image,
    )
  end

  def slice_for(keys, index:, total:)
    { index: index, total: total, payload_keys: keys }
  end

  def write_dir(model, destination, slice: nil, asset_files: nil)
    serializer = site_model::StaticSerializer.new(
      model, asset_files: asset_files,
    )
    result = serializer.write(destination, slice: slice)
    unless result.valid?
      raise result.errors.map { |item| "#{item.code}: #{item.message}" }.join("; ")
    end
    result
  end

  def tree_bytes(root)
    Dir.glob(File.join(root, "**", "*")).select { |path| File.file?(path) }
       .to_h do |path|
      [path.delete_prefix("#{root}/"), File.binread(path)]
    end
  end

  def route_signature(model)
    model.routes.map do |route|
      [route.path, route.file_path, route.title, route.kind, route.entry_ids]
    end
  end

  def search_signature(model)
    model.search.to_json
  end

  def navigation_signature(model)
    model.navigation.map(&:to_json)
  end

  it "writes identical full-metadata globals and disjoint route pages across shards" do
    full_model = build_full
    full_dir = File.join(dir, "full")
    write_dir(full_model, full_dir)
    full = tree_bytes(full_dir)

    slice_a = slice_for(["part-a/a-100"], index: 0, total: 2)
    slice_b = slice_for(["part-b/b-100"], index: 1, total: 2)
    model_a = build_slice("part-a/a-100")
    model_b = build_slice("part-b/b-100")

    expect(model_a.diagnostics.map(&:code)).not_to include("unresolved_payload")
    expect(model_b.diagnostics.map(&:code)).not_to include("unresolved_payload")
    expect(model_a).to be_valid
    expect(model_b).to be_valid
    expect(model_a.entry("part-b-en").content).to be_nil
    expect(model_b.entry("part-a-en").content).to be_nil
    expect(model_a.entry("part-a-en-clause-a-1").content).not_to be_nil
    expect(model_b.entry("part-b-en-clause-b-1").content).not_to be_nil

    expect(route_signature(model_a)).to eq(route_signature(full_model))
    expect(route_signature(model_b)).to eq(route_signature(full_model))
    expect(search_signature(model_a)).to eq(search_signature(full_model))
    expect(search_signature(model_b)).to eq(search_signature(full_model))
    expect(navigation_signature(model_a))
      .to eq(navigation_signature(full_model))
    expect(navigation_signature(model_b))
      .to eq(navigation_signature(full_model))

    dir_a = File.join(dir, "a")
    dir_b = File.join(dir, "b")
    write_dir(model_a, dir_a, slice: slice_a)
    write_dir(model_b, dir_b, slice: slice_b)
    shard_a = tree_bytes(dir_a)
    shard_b = tree_bytes(dir_b)

    route_files = full_model.routes.map(&:file_path)
    pages_a = shard_a.keys & route_files
    pages_b = shard_b.keys & route_files
    expect(pages_a & pages_b).to be_empty
    expect((pages_a | pages_b).sort).to eq(route_files.sort)

    globals_a = shard_a.keys - route_files
    globals_b = shard_b.keys - route_files
    expect(globals_a.sort).to eq((full.keys - route_files).sort)
    expect(globals_b.sort).to eq((full.keys - route_files).sort)
    globals_a.each { |path| expect(shard_a[path]).to eq(full[path]) }
    globals_b.each { |path| expect(shard_b[path]).to eq(full[path]) }

    union = shard_a.merge(shard_b)
    expect(union.keys.sort).to eq(full.keys.sort)
    expect(union).to eq(full)

    shared = File.join(dir, "shared")
    threads = [
      Thread.new { write_dir(model_a, shared, slice: slice_a) },
      Thread.new { write_dir(model_b, shared, slice: slice_b) },
    ]
    threads.each(&:join)
    expect(tree_bytes(shared)).to eq(full)
  end

  it "writes each payload member's assets from its owning shard" do
    root_a = File.join(dir, "root-a")
    root_b = File.join(dir, "root-b")
    [root_a, root_b].each_with_index do |root, index|
      FileUtils.mkdir_p(File.join(root, "images"))
      File.binwrite(
        File.join(root, "images", "pic.png"),
        "\x89PNG\r\n\x1a\n".b + "image-#{index}".b,
      )
    end
    roots = { "part-a/a-100" => root_a, "part-b/b-100" => root_b }
    full_model = build_full(with_image: true, with_roots: roots)
    asset_files = full_model.assets.filter_map do |asset|
      path = asset.path.to_s
      next unless path.start_with?("assets/content/")

      slug, relative = path.delete_prefix("assets/content/").split("/", 2)
      root = slug == "part-a-a-100" ? root_a : root_b
      [path, File.binread(File.join(root, relative))]
    end.to_h
    expect(asset_files.keys.sort).to eq(
      %w[
        assets/content/part-a-a-100/images/pic.png
        assets/content/part-b-b-100/images/pic.png
      ].sort,
    )

    full_dir = File.join(dir, "full-assets")
    write_dir(full_model, full_dir, asset_files: asset_files)
    full = tree_bytes(full_dir)
    slice_a = slice_for(["part-a/a-100"], index: 0, total: 2)
    slice_b = slice_for(["part-b/b-100"], index: 1, total: 2)
    dir_a = File.join(dir, "assets-a")
    dir_b = File.join(dir, "assets-b")
    write_dir(full_model, dir_a, slice: slice_a, asset_files: asset_files)
    write_dir(full_model, dir_b, slice: slice_b, asset_files: asset_files)
    shard_a = tree_bytes(dir_a)
    shard_b = tree_bytes(dir_b)

    asset_a = "assets/content/part-a-a-100/images/pic.png"
    asset_b = "assets/content/part-b-b-100/images/pic.png"
    expect(shard_a).to include(asset_a)
    expect(shard_a).not_to have_key(asset_b)
    expect(shard_b).to include(asset_b)
    expect(shard_b).not_to have_key(asset_a)
    union = shard_a.merge(shard_b)
    expect(union.keys.sort).to eq(full.keys.sort)
    full.each do |path, bytes|
      next if path == "asset-manifest.json"

      expect(union[path]).to eq(bytes), path
    end
    expect(shard_a["asset-manifest.json"]).to eq(shard_b["asset-manifest.json"])
    manifest = JSON.parse(shard_a["asset-manifest.json"])
    manifest_paths = Array(manifest["assets"]).map { |item| item["path"] }
    expect(manifest_paths).not_to include(asset_a, asset_b)
    expect(manifest_paths).to include("assets/site.css", "assets/search-index.json")
    full_manifest = JSON.parse(full["asset-manifest.json"])
    full_paths = Array(full_manifest["assets"]).map { |item| item["path"] }
    expect(full_paths).to include(asset_a, asset_b)
  end

  it "writes shard-identical globals and disjoint assets through pipeline slices" do
    root_a = File.join(dir, "pipeline-root-a")
    root_b = File.join(dir, "pipeline-root-b")
    [root_a, root_b].each_with_index do |root, index|
      FileUtils.mkdir_p(File.join(root, "images"))
      File.binwrite(
        File.join(root, "images", "pic.png"),
        "\x89PNG\r\n\x1a\n".b + "pipeline-image-#{index}".b,
      )
    end
    roots = { "part-a/a-100" => root_a, "part-b/b-100" => root_b }
    config = File.join(dir, "rendering-assets.yml")
    File.write(config, <<~YAML)
      schema_version: "1"
      collection: demo
      views:
        - name: pages
          query:
            predicates:
              - field: kind
                operator: in
                values: [publication, part, clause]
      layouts:
        - name: routes
          strategy: one-entry-per-route
          path_template: "{ancestor_path}/{slug}.html"
      profiles:
        - name: site-web
          kind: site
          version: "1"
      outputs:
        - name: site
          kind: site-static
          view: pages
          layout: routes
          profile: site-web
          destination: _site
    YAML

    shards = roots.keys.each_with_index.map do |key, index|
      part = key.start_with?("part-a") ? "a" : "b"
      clause = part == "a" ? "A-1" : "B-1"
      pipeline = collection::Pipeline.load(
        config_path: config, graph: graph, root: dir,
        builder_options: {
          payloads: {
            key => root_model(part: part, clause: clause, with_image: true),
          },
          payload_roots: { key => roots[key] },
          slice_payloads: [key],
          content_renderer_class: SliceSiteSpecModels::Renderer,
        },
        serializer_options: {
          slice: slice_for([key], index: index, total: 2),
        },
      )
      out = File.join(dir, "pipeline-shard-#{index}")
      result = pipeline.build(output: "site", destination_root: out)
      expect(result).to be_valid
      [result.model("site"), tree_bytes(File.join(out, "_site"))]
    end
    model_a, shard_a = shards[0]
    model_b, shard_b = shards[1]

    expect(route_signature(model_b)).to eq(route_signature(model_a))
    expect(model_a.diagnostics.map(&:code)).not_to include("unresolved_payload")
    expect(model_b.diagnostics.map(&:code)).not_to include("unresolved_payload")

    route_files = model_a.routes.map(&:file_path)
    pages_a = shard_a.keys & route_files
    pages_b = shard_b.keys & route_files
    expect(pages_a & pages_b).to be_empty
    expect((pages_a | pages_b).sort).to eq(route_files.sort)

    asset_a = "assets/content/part-a-a-100/images/pic.png"
    asset_b = "assets/content/part-b-b-100/images/pic.png"
    assets_a = shard_a.keys.grep(%r{\Aassets/content/})
    assets_b = shard_b.keys.grep(%r{\Aassets/content/})
    expect(assets_a).to eq([asset_a])
    expect(assets_b).to eq([asset_b])
    union = shard_a.merge(shard_b)
    expect(union).to include(asset_a, asset_b)

    globals_a = shard_a.keys - route_files - assets_a
    globals_b = shard_b.keys - route_files - assets_b
    expect(globals_a.sort).to eq(globals_b.sort)
    expect(globals_a).to include(
      "asset-manifest.json", "sitemap.xml", "robots.txt", "404.html",
      "index.html", "assets/site.css", "assets/search-index.json",
    )
    globals_a.each do |path|
      expect(shard_a[path]).to eq(shard_b[path]), path
    end
    manifest = JSON.parse(shard_a["asset-manifest.json"])
    manifest_paths = Array(manifest["assets"]).map { |item| item["path"] }
    expect(manifest_paths).not_to include(asset_a, asset_b)
    expect(manifest_paths).to include("assets/site.css", "assets/search-index.json")

    full_pipeline = collection::Pipeline.load(
      config_path: config, graph: graph, root: dir,
      builder_options: {
        payloads: {
          "part-a/a-100" => root_model(part: "a", clause: "A-1",
                                       with_image: true),
          "part-b/b-100" => root_model(part: "b", clause: "B-1",
                                       with_image: true),
        },
        payload_roots: roots,
        content_renderer_class: SliceSiteSpecModels::Renderer,
      },
    )
    full_out = File.join(dir, "pipeline-full")
    full_result = full_pipeline.build(output: "site",
                                      destination_root: full_out)
    expect(full_result).to be_valid
    full = tree_bytes(File.join(full_out, "_site"))
    expect(union.keys.sort).to eq(full.keys.sort)
    full.each do |path, bytes|
      next if path == "asset-manifest.json"

      expect(union[path]).to eq(bytes), path
    end
    full_manifest = JSON.parse(full["asset-manifest.json"])
    full_paths = Array(full_manifest["assets"]).map { |item| item["path"] }
    expect(full_paths).to include(asset_a, asset_b)
  end

  it "passes slice_payloads and slice through the collection pipeline" do
    config_file = File.join(dir, "rendering.yml")
    File.write(config_file, <<~YAML)
      schema_version: "1"
      collection: demo
      views:
        - name: pages
          query:
            predicates:
              - field: kind
                operator: in
                values: [publication, part, clause]
      layouts:
        - name: routes
          strategy: one-entry-per-route
          path_template: "{ancestor_path}/{slug}.html"
      profiles:
        - name: site-web
          kind: site
          version: "1"
      outputs:
        - name: site
          kind: site-static
          view: pages
          layout: routes
          profile: site-web
          destination: _site
    YAML
    graph_object = graph
    key_a = "part-a/a-100"
    key_b = "part-b/b-100"
    pipeline = collection::Pipeline.load(
      config_path: config_file, graph: graph_object, root: dir,
      builder_options: {
        payloads: {
          key_a => root_model(part: "a", clause: "A-1"),
          key_b => root_model(part: "b", clause: "B-1"),
        },
        slice_payloads: [key_a],
        content_renderer_class: SliceSiteSpecModels::Renderer,
      },
      serializer_options: {
        slice: slice_for([key_a], index: 0, total: 2),
      },
    )
    destination_root = File.join(dir, "pipeline-out")
    result = pipeline.build(output: "site", destination_root: destination_root)
    expect(result).to be_valid
    summary = result.output("site")
    model = result.model("site")
    expect(model.diagnostics.map(&:code)).not_to include("unresolved_payload")
    expect(model.entry("part-a-en").content).not_to be_nil
    expect(model.entry("part-b-en").content).to be_nil

    route_a = model.routes.find do |route|
      route.entry_ids.include?("part-a-en")
    end
    route_b = model.routes.find do |route|
      route.entry_ids.include?("part-b-en")
    end
    expect(route_a).not_to be_nil
    expect(route_b).not_to be_nil
    expect(summary.files).to include(route_a.file_path)
    expect(summary.files).not_to include(route_b.file_path)
    expect(File.file?(File.join(destination_root, "_site", route_a.file_path)))
      .to be(true)
    expect(File.file?(File.join(destination_root, "_site", route_b.file_path)))
      .to be(false)
    expect(File.file?(File.join(destination_root, "_site", "sitemap.xml")))
      .to be(true)
  end

  it "builds a slice whose member has no resolvable fragment entries as omitted" do
    payload = root_model(part: "a", clause: "A-1", missing_clause: false)
    model = build_model(
      payloads: { "part-a/a-100" => payload },
      slice_payloads: ["part-a/a-100"],
      missing_clause: true,
    )

    unless model.valid?
      raise model.errors.map { |item| "#{item.code}: #{item.message}" }.join("; ")
    end
    expect(model.diagnostics.map(&:code)).not_to include("unresolved_payload")
    missing = model.entry("part-a-en-clause-z-999")
    expect(missing.omitted).to be true
    expect(missing.content).to be_nil
    expect(model.diagnostics.map(&:code))
      .to include("omitted_unresolved_fragment")
    expect(model.routes.map(&:path)).not_to include(missing.route)

    matched = model.entry("part-a-en-clause-a-1")
    expect(matched.omitted).to be_falsey
    expect(matched.content.html).to include("A-1 Purpose")
    expect(model.routes.map(&:path)).to include(matched.route)
  end
end
