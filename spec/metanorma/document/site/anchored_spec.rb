# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/site/builder"

# Presentation XML links to an element by its anchor while the page carries
# the element's id; repeated bibliography ids and outside citations are
# reported by class.
RSpec.describe "anchors in presentation XML" do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:model) do
    Metanorma::Standoc::Document::Root.from_xml(
      File.read(File.join(directory, "anchored.presentation.xml")),
    )
  end
  let(:collection) do
    Metanorma::DocumentCollection::Root.new(
      doc_container: [Metanorma::DocumentCollection::DocContainer.new(id: "kites")],
    )
  end
  let(:graph) { Metanorma::Document::Site::Graph.new(collection, documents: { "kites" => model }) }
  let(:resolver) { Metanorma::Document::Site::LinkResolver.new(graph) }
  let(:scope) { graph.nodes.find { |n| n.source_id == "scope" } }
  let(:out) { Dir.mktmpdir("site") }

  after { FileUtils.remove_entry(out) }

  it "resolves figure and table anchors to the page and the element's id" do
    figure = resolver.resolve(scope, "kite-figure")
    expect([figure.status, figure.href]).to eq([:internal, "#_8f1a0c2e-invented-1"])
    table = resolver.resolve(graph.nodes.first, "kite-table")
    expect(table.href).to eq("clauses/1.html#_8f1a0c2e-invented-2")
  end

  it "groups repeated bibliography ids as the citation class, first one wins" do
    expect(resolver.registry.duplicates.map { |d| d[:class] }.tally)
      .to eq("citation" => 1, "ParagraphBlock" => 1)
    entry = resolver.registry.lookup("kites", "Invented Kite Guide:2020")
    expect(entry.node.kind).to eq(:references)
  end

  it "reports a missing citation separately from a missing ordinary id" do
    graph.nodes.each { |n| n.outgoing_links.each { |t| resolver.resolve(n, t) } }
    before = resolver.missing_by_class
    expect(before["reference"]).to be >= 1
    resolver.resolve(scope, "Other Work:2021")
    expect(resolver.missing_by_class).to eq(before.merge("citation" => before.fetch("citation", 0) + 1))
  end

  it "builds with no missing figure or table link; only the lost id fails the build" do
    report = Metanorma::Document::Site::Builder.new(
      collection, documents: { "kites" => model }, directories: { "kites" => directory }
    ).build(out)
    expect(report.missing_links).to include("kites: lost-id")
    expect(report.missing_links).not_to include("kites: kite-figure", "kites: kite-table")
    expect(report.duplicate_anchors).to eq("citation" => 1, "ParagraphBlock" => 1)
    expect(report.failed?).to be(true)
    html = File.read(File.join(out, "kites/introduction.html"))
    expect(html).to include('href="clauses/1.html#_8f1a0c2e-invented-1"')
    expect(File.read(File.join(out, "kites/clauses/1.html"))).to include('id="_8f1a0c2e-invented-1"')
  end

  it "points diagram map links at the right page and fragment and counts source file links" do
    report = Metanorma::Document::Site::Builder.new(
      collection, documents: { "kites" => model }, directories: { "kites" => directory }
    ).build(out)
    svg = File.read(File.join(out, "kites/clauses/1.html"))[%r{<svg[^>]*0 0 40 40.*?</svg>}m]
    expect(svg).to include('href="#_8f1a0c2e-invented-2"') # same page: plain fragment
    expect(svg).to include('href="#scope"') # replaced by the target's xref
    expect(svg).to include('href="https://example.test/x"')
    expect(svg).not_to match(/javascript/i)
    expect(svg).not_to match(/href="[12]"/) # replaced or dropped
    expect(report.source_relative_links).to eq(1)
    expect(report.missing_by_class).to eq("reference" => 2, "citation" => 1)
  end

  describe "missing target classes" do
    it "treats a missing id with a colon as an ordinary reference, local or cross-document" do
      %w[clause:1 kites#clause:1 other#clause:1].each do |target|
        link = resolver.resolve(scope, target)
        expect(link.status).to eq(:missing), target
      end
      expect(resolver.missing_by_class).to eq("reference" => 3)
    end

    it "keeps spaced and urn: identifiers as citations, and fails the build only for references" do
      resolver.resolve(scope, "Some Work 2020")
      resolver.resolve(scope, "urn:iso:std:iso:1234")
      expect(resolver.missing_by_class).to eq("citation" => 2)
      report = Metanorma::Document::Site::Builder::Report
      expect(report.new(missing_by_class: resolver.missing_by_class, missing_assets: []).failed?).to be(false)
      expect(report.new(missing_by_class: { "citation" => 1, "reference" => 1 }, missing_assets: []).failed?).to be(true)
      expect(report.new(missing_by_class: {}, missing_assets: [{ source: "x" }]).failed?).to be(true)
    end
  end

  describe "citation misses" do
    def para(xml)
      Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(xml)
    end

    def build_report(xml)
      model.sections.clause.first.paragraphs = [para(xml)]
      Metanorma::Document::Site::Builder.new(
        collection, documents: { "kites" => model }, directories: { "kites" => directory }
      ).build(out)
    end

    it "records a missing eref bibliography id as citations that do not fail the build" do
      plain = build_report("<p>Plain.</p>").missing_by_class
      baseline = plain["citation"].to_i
      report = build_report('<p>See <eref bibitemid="missing-work">cite</eref> and <eref bibitemid="Missing Work 2">c2</eref>.</p>')
      expect(report.missing_by_class["citation"]).to eq(baseline + 2)
      expect(report.missing_links).to include("kites: missing-work", "kites: Missing Work 2")
      expect(report.missing_by_class["reference"]).to eq(plain["reference"]) # citations never add references
    end

    it "does not count a resolved bibliography id" do
      baseline = build_report("<p>Plain.</p>").missing_by_class["citation"].to_i
      report = build_report('<p>See <eref bibitemid="Invented Kite Guide:2020">notes</eref>.</p>')
      expect(report.missing_by_class["citation"].to_i).to eq(baseline)
    end

    it "keeps a reference failure when an eref names the same missing target, in either order" do
      [%w[cite resolve], %w[resolve cite]].each do |order|
        fresh = Metanorma::Document::Site::LinkResolver.new(graph)
        order.each do |step|
          step == "cite" ? fresh.cite(scope, "shared-id") : fresh.resolve(scope, "shared-id")
        end
        expect(fresh.missing_by_class).to eq("reference" => 1), order.inspect
      end
      other = Metanorma::Document::Site::LinkResolver.new(graph)
      other.cite(scope, "only-cited")
      other.cite(scope, "only-cited")
      expect(other.missing_by_class).to eq("citation" => 1)
    end
  end
end
