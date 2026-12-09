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
end
