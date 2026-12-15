# frozen_string_literal: true

require "spec_helper"
require "metanorma/document/site/link_resolver"

RSpec.describe Metanorma::Document::Site::LinkResolver do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:collection) do
    Metanorma::DocumentCollection::Root.from_xml(
      File.read(File.join(directory, "collection.xml")),
    )
  end
  let(:documents) do
    collection.entry.entry.to_h do |entry|
      [entry.target, Metanorma::Standoc::Document::Root.from_xml(
        File.read(File.join(directory, entry.fileref)),
      )]
    end
  end
  let(:graph) { Metanorma::Document::Site::Graph.new(collection, documents: documents) }
  let(:resolver) { described_class.new(graph) }
  let(:registry) { resolver.registry }
  let(:addresses) { resolver.addresses }

  def node(id, key = "lantern-frame")
    graph.nodes.find { |n| n.document_key == key && n.source_id == id }
  end

  describe "page addresses" do
    it "derives them from position, starting with the document" do
      expect(graph.nodes.map { |n| addresses.address(n) }).to eq(
        %w[/lantern-frame/foreword /lantern-frame/introduction
           /lantern-frame/clauses/1 /lantern-frame/clauses/2
           /lantern-frame/clauses/2-1 /lantern-frame/clauses/2-1-1
           /lantern-frame/clauses/2-2 /lantern-frame/annexes/A
           /lantern-frame/annexes/A-1 /lantern-frame/bibliography
           /lantern-signal/foreword /lantern-signal/introduction
           /lantern-signal/clauses/1 /lantern-signal/clauses/2
           /lantern-signal/clauses/2-1 /lantern-signal/annexes/A
           /lantern-signal/bibliography],
      )
      expect(graph.roots.map { |r| addresses.address(r) })
        .to eq(%w[/lantern-frame /lantern-signal])
    end

    it "gives identical addresses on two runs" do
      again = Metanorma::Document::Site::Graph.new(collection, documents: documents)
      expect(Metanorma::Document::Site::PageAddresses.new(again).then do |a|
        again.nodes.map { |n| a.address(n) }
      end).to eq(graph.nodes.map { |n| addresses.address(n) })
    end
  end

  describe "anchor registry" do
    it "lets equal ids in two documents coexist" do
      expect(registry.lookup("lantern-frame", "scope").node).to eq(node("scope"))
      expect(registry.lookup("lantern-signal", "scope").node)
        .to eq(node("scope", "lantern-signal"))
      expect(registry.duplicates).to be_empty
    end

    it "gives figures, tables and bibliography entries to their section's page" do
      expect(registry.lookup("lantern-frame", "frame-sketch").node).to eq(node("assembly"))
      expect(registry.lookup("lantern-frame", "frame-sizes").node).to eq(node("assembly"))
      expect(registry.lookup("lantern-frame", "workshop-notes").node).to eq(node("bibliography"))
    end

    it "keeps the first of a duplicate id inside one document and reports it" do
      documents.fetch("lantern-frame").sections.clause.last.id = "scope"
      expect(registry.lookup("lantern-frame", "scope").node).to eq(node("scope"))
      expect(registry.duplicates).to eq([{ document: "lantern-frame", id: "scope", class: "clause" }])
    end

    it "keeps the first occurrence in source order even when a nested section holds it" do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc"><sections>
          <clause id="outer"><title>O</title>
            <clause id="inner"><title>I</title><figure id="dup"><name>F</name></figure></clause>
            <p id="dup">Later</p>
            <p id="late-only">x</p>
          </clause>
        </sections></metanorma>
      XML
      model = Metanorma::Standoc::Document::Root.from_xml(xml)
      g = Metanorma::Document::Site::Graph.new(collection, documents: documents.merge("lantern-frame" => model))
      reg = Metanorma::Document::Site::AnchorRegistry.new(g)
      inner = g.nodes.find { |n| n.document_key == "lantern-frame" && n.source_id == "inner" }
      outer = g.nodes.find { |n| n.document_key == "lantern-frame" && n.source_id == "outer" }
      expect(reg.lookup("lantern-frame", "dup").node).to eq(inner)
      expect(reg.lookup("lantern-frame", "late-only").node).to eq(outer)
      expect(reg.duplicates).to match([a_hash_including(document: "lantern-frame", id: "dup")])
    end

    it "does not index a document identifier's text as an anchor" do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc"><bibliography>
          <references id="refs"><title>R</title>
            <bibitem id="b1"><docidentifier type="X">ABC 1-1</docidentifier></bibitem>
            <bibitem id="b2"><docidentifier type="X">ABC 1-1</docidentifier></bibitem>
          </references></bibliography></metanorma>
      XML
      model = Metanorma::Standoc::Document::Root.from_xml(xml)
      g = Metanorma::Document::Site::Graph.new(collection, documents: documents.merge("lantern-frame" => model))
      reg = Metanorma::Document::Site::AnchorRegistry.new(g)
      expect(reg.lookup("lantern-frame", "ABC 1-1")).to be_nil
      expect(reg.lookup("lantern-frame", "b1")).not_to be_nil
      expect(reg.duplicates).to be_empty
    end

    it "does not treat an element named like a section, inside content, as a section" do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc"><bibliography>
          <references id="refs"><title>R</title>
            <bibitem id="b1"><formattedref>Invented.</formattedref><abstract><p id="in-abstract">Words.</p></abstract></bibitem>
          </references></bibliography></metanorma>
      XML
      model = Metanorma::Standoc::Document::Root.from_xml(xml)
      g = Metanorma::Document::Site::Graph.new(collection, documents: documents.merge("lantern-frame" => model))
      reg = Metanorma::Document::Site::AnchorRegistry.new(g)
      expect(reg.lookup("lantern-frame", "b1").node.source_id).to eq("refs")
    end

    it "indexes a section without an id under its generated anchor and counts it" do
      expect(registry.generated.size).to eq(1)
      generated = registry.generated.first
      expect(registry.lookup("lantern-frame", generated.anchor).node).to eq(generated)
    end
  end

  describe "resolving links" do
    it "links across documents to the right page and anchor" do
      link = resolver.resolve(node("introduction"), "lantern-signal#scope")
      expect(link.status).to eq(:cross_document)
      expect(link.href).to eq("../lantern-signal/clauses/1.html#scope")
    end

    it "links within a document, on the same page and to another" do
      expect(resolver.resolve(node("assembly"), "frame-sketch").href).to eq("#frame-sketch")
      expect(resolver.resolve(node("introduction"), "scope").href).to eq("clauses/1.html#scope")
      expect(resolver.resolve(node("pins"), "workshop-notes").href)
        .to eq("../bibliography.html#workshop-notes")
    end

    it "links to a figure, a table and a bibliography entry" do
      from = node("scope")
      expect(resolver.resolve(from, "frame-sketch").href).to eq("2.html#frame-sketch")
      expect(resolver.resolve(from, "frame-sizes").href).to eq("2.html#frame-sizes")
      expect(resolver.resolve(from, "workshop-notes").href).to eq("../bibliography.html#workshop-notes")
    end

    it "marks a missing target and a missing document as missing, without an href" do
      missing = resolver.resolve(node("scope"), "nowhere")
      expect([missing.status, missing.href]).to eq([:missing, nil])
      expect(resolver.resolve(node("scope"), "other-doc#scope").status).to eq(:missing)
      expect(resolver.resolve(node("scope"), "lantern-signal#nowhere").status).to eq(:missing)
      expect(resolver.missing).to include(["lantern-frame", "nowhere"])
    end

    it "leaves external links alone and links to a document's own page" do
      expect(resolver.resolve(node("scope"), "https://example.test/a").href)
        .to eq("https://example.test/a")
      expect(resolver.resolve(node("scope"), "lantern-signal").href)
        .to eq("../../lantern-signal/index.html")
    end

    it "extracts every outgoing link of the collection with its status" do
      statuses = resolver.extract.map(&:status).tally
      expect(statuses).to eq(internal: 2, cross_document: 4)
    end
  end

  describe "safe URLs" do
    it "writes no link for executable schemes, in any case, and keeps web and mail links" do
      from = node("scope")
      %w[javascript:alert(1) JaVaScRiPt:alert(1) data:text/html,x vbscript:x].each do |target|
        link = resolver.resolve(from, target)
        expect([link.status, link.href]).to eq([:missing, nil]), target
      end
      expect(resolver.resolve(from, "HTTPS://example.test/a").status).to eq(:external)
      expect(resolver.resolve(from, "mailto:a@example.test").href).to eq("mailto:a@example.test")
    end

    it "prefers a registered id over its look of a scheme" do
      documents.fetch("lantern-frame").sections.clause.first.id = "sec:scope"
      link = described_class.new(
        Metanorma::Document::Site::Graph.new(collection, documents: documents),
      ).then { |r| r.resolve(r.registry.lookup("lantern-frame", "sec:scope").node, "sec:scope") }
      expect(link.status).to eq(:internal)
    end
  end

  describe "file names and URLs" do
    def graph_for(keys)
      coll = Metanorma::DocumentCollection::Root.new(
        doc_container: keys.map { |k| Metanorma::DocumentCollection::DocContainer.new(id: k) },
      )
      docs = keys.to_h do |k|
        [k, Metanorma::Standoc::Document::Root.from_xml(
          File.read(File.join(directory, "lantern-frame.presentation.xml")),
        )]
      end
      Metanorma::Document::Site::Graph.new(coll, documents: docs)
    end

    it "keeps every file under the site root, even for . and .. keys" do
      g = graph_for([".", "..", "a.b", "a/../b"])
      a = Metanorma::Document::Site::PageAddresses.new(g)
      files = (g.roots + g.nodes).map { |n| a.file(n) }
      files.each do |file|
        expect(Pathname.new(file).cleanpath.to_s).to eq(file)
        expect(file).not_to start_with("..", "/")
        expect(file.split("/")).not_to include("..", ".")
      end
      expect(files.uniq).to eq(files)
    end

    it "gives URLs that decode to the generated file for + % and unicode keys" do
      g = graph_for(["a+b", "100%", "caf\u00e9"])
      a = Metanorma::Document::Site::PageAddresses.new(g)
      pairs = g.roots.product(g.nodes.first(4))
      pairs.each do |from, to|
        url = a.relative(from, to)
        decoded = url.split("/").map { |p| URI.decode_www_form_component(p.gsub("+", "%2B")) }.join("/")
        expect(Pathname.new(a.file(from)).dirname.join(decoded).cleanpath.to_s).to eq(a.file(to))
      end
    end

    it "gives repeated top-level sections and their children distinct files" do
      model = documents.fetch("lantern-frame")
      refs = Metanorma::Standoc::Document::Root.from_xml(<<~XML).bibliography
        <metanorma xmlns="https://www.metanorma.org/ns/standoc"><bibliography>
          <references id="r1"><title>A</title><references id="r1a"><title>A1</title></references><references id="r1b"><title>A2</title></references></references>
          <references id="r2"><title>B</title><references id="r2a"><title>B1</title></references></references>
        </bibliography></metanorma>
      XML
      model.bibliography = refs
      g = Metanorma::Document::Site::Graph.new(collection, documents: documents)
      a = Metanorma::Document::Site::PageAddresses.new(g)
      files = (g.roots + g.nodes).map { |n| a.file(n) }
      expect(files.uniq.size).to eq(files.size)
      expect(files.grep(/bibliography/).size).to be >= 5
    end
  end
end
