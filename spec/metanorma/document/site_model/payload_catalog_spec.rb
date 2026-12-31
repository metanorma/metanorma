# frozen_string_literal: true

require "spec_helper"

module FragmentPayloadSpecModels
  class SubSection < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :title, :string
  end

  class Section < Lutaml::Model::Serializable
    attribute :id, :string
    attribute :anchor, :string
    attribute :number, :string
    attribute :title, :string
    attribute :clause, SubSection, collection: true
  end

  class Sections < Lutaml::Model::Serializable
    attribute :clause, Section, collection: true
  end

  class Root < Lutaml::Model::Serializable
    attribute :bibdata, :string
    attribute :sections, Sections
  end

  # Renders a fragment model to its native heading and anchor markup; the
  # builder tests inject it so fragment resolution is checked without a
  # flavor renderer.
  class Renderer
    attr_accessor :document, :link_resolver, :theme, :citation_localities

    def render(model, level: 1)
      %(<div id="#{model.id}"><h#{level}>#{model.title}</h#{level}></div>)
    end

    def render_footnotes_section
      ""
    end
  end
end

RSpec.describe Metanorma::Document::SiteModel::PayloadCatalog do
  let(:collection) { Metanorma::Document::Collection }

  def node(id:, kind:, title:, payload_ref: nil, anchor: nil, number: nil,
           model_id: nil, aliases: [])
    metadata = {}
    metadata["anchor"] = anchor if anchor
    metadata["number"] = number if number
    metadata["model_id"] = model_id if model_id
    collection::InformationNode.new(
      id: id,
      kind: kind,
      title: title,
      identity: collection::Identity.new(
        canonical: "urn:demo:#{id}", aliases: aliases,
      ),
      payload: payload_ref && collection::PayloadReference.new(
        family: "document", ref: payload_ref,
      ),
      metadata: metadata,
    )
  end

  def sub_section(id, title)
    FragmentPayloadSpecModels::SubSection.new(
      id: id, anchor: id, title: title,
    )
  end

  def root_model
    FragmentPayloadSpecModels::Root.new(
      bibdata: "bib",
      sections: FragmentPayloadSpecModels::Sections.new(
        clause: [
          FragmentPayloadSpecModels::Section.new(
            id: "_section_100_general",
            anchor: "_section_100_general",
            number: "100",
            title: "General",
            clause: [sub_section("A-101", "Purpose")],
          ),
        ],
      ),
    )
  end

  def section_node
    node(id: "part-a-section-100-en", kind: "section",
         title: "Section 100 - General", payload_ref: "part-a/a-100",
         number: "100")
  end

  def clause_node
    node(id: "part-a-section-100-clause-a-101-en", kind: "clause",
         title: "A-101 Purpose", anchor: "A-101")
  end

  it "resolves a clause entry to its node in the ancestor's model tree" do
    root = root_model
    catalog = described_class.new(payloads: { "part-a/a-100" => root })
    resolution = catalog.resolve(clause_node, ancestors: [section_node])

    expect(resolution.model.id).to eq("A-101")
    expect(resolution.document).to equal(root)
    expect(resolution.doc_key).to eq("part-a/a-100")
  end

  it "resolves a section leaf entry by its number in the model tree" do
    root = root_model
    catalog = described_class.new(payloads: { "part-a/a-100" => root })
    resolution = catalog.resolve(section_node)

    expect(resolution.model.id).to eq("_section_100_general")
    expect(resolution.document).to be(root)
  end

  it "locates an unanchored clause by its model element id" do
    intro = node(
      id: "part-a-section-100-clause-0-en", kind: "clause",
      title: "General", model_id: "_section_100_general",
    )
    catalog = described_class.new(payloads: { "part-a/a-100" => root_model })
    resolution = catalog.resolve(intro, ancestors: [section_node])

    expect(resolution.model.id).to eq("_section_100_general")
  end

  it "resolves a clause inside a sections-only payload" do
    payload = root_model.sections
    catalog = described_class.new(payloads: { "part-a/a-100" => payload })
    resolution = catalog.resolve(clause_node, ancestors: [section_node])

    expect(resolution.model.id).to eq("A-101")
    expect(resolution.doc_key).to eq("part-a/a-100")
  end

  it "keeps a whole-document entry on the document root" do
    document = node(id: "document-doc-1-en", kind: "document",
                    title: "Doc", payload_ref: "doc-1")
    root = root_model
    catalog = described_class.new(payloads: { "doc-1" => root })
    resolution = catalog.resolve(document)

    expect(resolution.model).to be(root)
    expect(resolution.document).to be(root)
  end
end

RSpec.describe "Fragment payload entries" do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model) { Metanorma::Document::SiteModel }

  def node(id:, kind:, title:, payload_ref: nil, anchor: nil, number: nil)
    metadata = {}
    metadata["anchor"] = anchor if anchor
    metadata["number"] = number if number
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
    part = node(id: "part-a-en", kind: "part", title: "Part A")
    section = node(id: "part-a-section-100-en", kind: "section",
                   title: "Section 100 - General",
                   payload_ref: "part-a/a-100", number: "100")
    clause = node(id: "part-a-section-100-clause-a-101-en", kind: "clause",
                  title: "A-101 Purpose", anchor: "A-101")
    nodes = [part, section, clause]
    relations = [
      collection::Relation.new(type: "contains", from: part.id,
                               to: section.id, order: 1, role: "section"),
      collection::Relation.new(type: "contains", from: section.id,
                               to: clause.id, order: 1, role: "clause"),
    ]
    if missing_clause
      missing = node(id: "part-a-section-100-clause-z-999-en", kind: "clause",
                     title: "Z-999 Missing Clause", anchor: "Z-999")
      nodes << missing
      relations << collection::Relation.new(
        type: "contains", from: section.id, to: missing.id, order: 2,
        role: "clause",
      )
    end
    collection::Graph.new(nodes: nodes, relations: relations)
  end

  def model_root
    FragmentPayloadSpecModels::Root.new(
      bibdata: "bib",
      sections: FragmentPayloadSpecModels::Sections.new(
        clause: [
          FragmentPayloadSpecModels::Section.new(
            id: "_section_100_general",
            anchor: "_section_100_general",
            number: "100",
            title: "General",
            clause: [
              FragmentPayloadSpecModels::SubSection.new(
                id: "A-101", anchor: "A-101", title: "A-101 Purpose",
              ),
            ],
          ),
        ],
      ),
    )
  end

  def build_model(kinds, missing_clause: false, payloads: true, site: nil)
    view = collection::View.new(
      name: "pages",
      query: collection::NodeQuery.new(
        predicates: [collection::Predicate.new(
          field: "kind", operator: "in", values: kinds,
        )],
      ),
    )
    layout = collection::OutputLayout.new(
      name: "routes", strategy: "one-entry-per-route",
      path_template: "{ancestor_path}/{slug}.html",
    )
    options = {
      graph: graph(missing_clause: missing_clause), view: view,
      layout: layout,
      content_renderer_class: FragmentPayloadSpecModels::Renderer,
    }
    options[:payloads] = { "part-a/a-100" => model_root } if payloads
    options[:site] = site if site
    site_model.build(**options)
  end

  it "fills a clause entry's content from the model fragment" do
    model = build_model(%w[section clause])
    entry = model.entry("part-a-section-100-clause-a-101-en")

    expect(entry.content).not_to be_nil
    expect(entry.content.source_ref).to eq("part-a/a-100")
    expect(entry.content.html).to include('id="A-101"')
    expect(entry.content.html).to include("A-101 Purpose")
  end

  it "fills a section leaf entry's content from its model fragment" do
    model = build_model(%w[section clause])
    entry = model.entry("part-a-section-100-en")

    expect(entry.content.html).to include('id="_section_100_general"')
  end

  it "indexes cross-entry anchors to the clause route" do
    model = build_model(%w[section clause])
    clause = model.entry("part-a-section-100-clause-a-101-en")

    expect(clause.route).to include("clause")
    expect(clause.route).to end_with(".html")
  end

  it "omits and warns for a clause with no counterpart in any payload model tree" do
    model = build_model(%w[section clause], missing_clause: true)
    missing = model.entry("part-a-section-100-clause-z-999-en")

    expect(missing.omitted).to be true
    expect(missing.content).to be_nil
    expect(model.routes.map(&:path)).not_to include(missing.route)
    warning = model.diagnostics.find do |diagnostic|
      diagnostic.code == "omitted_unresolved_fragment"
    end
    expect(warning).not_to be_nil
    expect(warning.severity).to eq("warning")
    expect(warning.details["entry_id"]).to eq(missing.id)
    expect(warning.details["reason"]).to eq("no_payload_fragment")
    expect(model.warnings.map(&:code)).to include("omitted_unresolved_fragment")
    expect(model).to be_valid

    matched = model.entry("part-a-section-100-clause-a-101-en")
    expect(matched.omitted).to be_falsey
    expect(matched.content.html).to include("A-101 Purpose")
    expect(model.routes.map(&:path)).to include(matched.route)
    expect(model.search.documents.map(&:id)).to include(matched.id)
    expect(model.search.documents.map(&:id)).not_to include(missing.id)
    expect(model.sitemap.entries.map(&:path)).not_to include(missing.route)
    expect(model.consistency_diagnostics.map(&:code))
      .not_to include("orphan_view_entry")
  end

  it "drops redirects whose target is an omitted clause route" do
    baseline = build_model(%w[section clause], missing_clause: true)
    missing = baseline.entry("part-a-section-100-clause-z-999-en")
    matched = baseline.entry("part-a-section-100-clause-a-101-en")
    site = collection::SiteSettings.new(redirects: [
      collection::Redirect.new(
        from: "/old.html", to: missing.route, status: 301, reason: "alias",
      ),
      collection::Redirect.new(
        from: "/older.html", to: "/old.html", status: 301, reason: "alias",
      ),
      collection::Redirect.new(
        from: "/good.html", to: matched.route, status: 301,
        reason: "configured",
      ),
    ])

    model = build_model(%w[section clause], missing_clause: true, site: site)

    expect(model).to be_valid
    expect(model.diagnostics.map(&:code))
      .not_to include("unresolved_redirect_target")
    expect(model.redirects.map(&:from)).to eq(["/good.html"])
    expect(model.redirects.map(&:to)).to eq([matched.route])
    expect(model.route_by_path(missing.route)).to be_nil
    expect(model.route_by_path(matched.route).aliases).to include("/good.html")
  end
end

RSpec.describe Metanorma::Document::SiteModel::HeadingExtractor do
  let(:site_model) { Metanorma::Document::SiteModel }

  def entry(html)
    site_model::ViewEntry.new(
      id: "fragment", route: "/fragment.html",
      content: site_model::Content.new(media_type: "text/html", html: html),
    )
  end

  it "records the h1 clause heading of a fragment page in the contents" do
    fragment = entry(
      '<div id="A-101"><h1>A-101 Purpose</h1>' \
      '<div id="A-101.1"><h2>A-101.1 Scope</h2></div></div>',
    )
    described_class.new([fragment]).apply

    expect(fragment.content.headings.map(&:text))
      .to eq(["A-101 Purpose", "A-101.1 Scope"])
    expect(fragment.content.headings.first.level).to eq(1)
  end

  it "keeps the h1 document title out of a whole-document page" do
    document = entry(
      '<div class="main-section"><h1>Cover Title</h1>' \
      '<div id="A-101"><h2>A-101 Purpose</h2></div></div>',
    )
    described_class.new([document]).apply

    expect(document.content.headings.map(&:text)).to eq(["A-101 Purpose"])
    expect(document.content.headings.first.level).to eq(2)
  end
end
