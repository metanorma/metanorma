# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "json"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

RSpec.describe Metanorma::Document::Site::CollectionLoader, ".build gate fields" do
  let(:root) { Dir.mktmpdir("site-gate") }
  let(:out) { Dir.mktmpdir("site-gate-out") }

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(out)
  end

  def member(dir, body)
    path = File.join(root, "documents", dir, "document.presentation.xml")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, <<~XML)
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Member #{dir}</title></bibdata>
        <sections>#{body}</sections>
      </metanorma>
    XML
  end

  def build
    described_class.build(Metanorma::Document::CLI::ToSiteOptions.new(input: root, output: out))
  end

  it "passes a clean collection and counts per member" do
    member("one", %(<clause id="a"><title>A</title><p>See <xref target="two#b">b</xref>.</p></clause>))
    member("two", %(<clause id="b"><title>B</title><p>Text.</p></clause>))
    report = build
    expect(report.gate).to eq(pass: true, reasons: [])
    expect(report.documents).to eq(
      "one" => { pages: 2, links: { cross_document: 1 }, missing: 0, broken_fragments: 0 },
      "two" => { pages: 2, links: {}, missing: 0, broken_fragments: 0 },
    )
    expect(JSON.parse(File.read(File.join(out, "site-report.json"))).fetch("gate")).to eq("pass" => true, "reasons" => [])
  end

  it "fails the gate with a reason per kind of defect" do
    member("one", %(<clause id="a"><title>A</title><p><xref target="two#nowhere">x</xref><link target="../../none.html">y</link></p></clause>))
    member("two", %(<clause id="b"><title>B</title><p>Text.</p></clause>))
    report = build
    expect(report.gate).to eq(pass: false, reasons: ["1 missing links", "1 missing files"])
    expect(report.documents.fetch("one")).to include(missing: 1)
  end

  it "drops numbered diagram hotspots with no svgmap target, counted apart, without failing the gate" do
    svg = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><a href="3"><rect width="2" height="2"/></a></svg>)
    member("one", %(<clause id="a"><title>A</title><figure id="f"><name>F</name><image src="data:image/svg+xml;base64,PHN2Zy8+" mimetype="image/svg+xml">#{svg}</image></figure></clause>))
    report = build
    expect(report.gate).to eq(pass: true, reasons: [])
    expect(report.missing_files).to be_empty
    expect(report.unmapped_hotspots).to eq(["one: 3"])
    page = File.read(File.join(out, "one/clauses/1.html"))
    expect(page).to include("<rect")
    expect(page).not_to include('href="3"')
  end

  it "resolves a diagram link written without the id suffix the collection gave every id of the member" do
    svg = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><a href="#b.thing"><rect/></a><a href="#b.other"><rect/></a></svg>)
    figure = %(<figure id="f_two_words"><name>F</name><image src="data:image/svg+xml;base64,PHN2Zy8+" mimetype="image/svg+xml">#{svg}</image></figure>)
    member("one", %(<clause id="a_two_words"><title>A</title>#{figure}</clause><clause id="b_two_words"><title>B</title><p id="b.thing_two_words">Thing.</p></clause>))
    report = build
    expect(report.missing_links).to eq(["one: b.other"])
    expect(File.read(File.join(out, "one/clauses/1.html"))).to include('href="2.html#b.thing_two_words"')
  end

  def diagram(target)
    %(<figure id="f_x1"><name>F</name><image src="data:image/svg+xml;base64,PHN2Zy8+" mimetype="image/svg+xml"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8"><a href="##{target}"><rect/></a></svg></image></figure>)
  end

  it "prefers an existing exact id over the suffixed id" do
    member("one", %(<clause id="a_x1"><title>A</title>#{diagram('b.thing')}</clause><clause id="b_x1"><title>B</title><p id="b.thing">Exact.</p><p id="b.thing_x1">Suffixed.</p></clause>))
    expect(build.missing_links).to be_empty
    expect(File.read(File.join(out, "one/clauses/1.html"))).to include('href="2.html#b.thing"')
  end

  it "does not resolve a diagram link to a longer id with the same prefix" do
    member("one", %(<clause id="a_x1"><title>A</title>#{diagram('x.state')}</clause><clause id="b_x1"><title>B</title><p id="x.state_definition_x1">Definition.</p></clause>))
    expect(build.missing_links).to eq(["one: x.state"])
  end

  it "does not infer a suffix shared by only half of a member's ids" do
    member("one", %(<clause id="a"><title>A</title>#{diagram('b.thing')}</clause><clause id="b"><title>B</title><p id="b.thing_x1">Thing.</p></clause>))
    expect(build.missing_links).to eq(["one: b.thing"])
  end

  it "checks a link's fragment against the ids of the page as written" do
    member("one", %(<clause id="a"><title>A</title><p id="para">Text.</p></clause>))
    source = described_class.load(Metanorma::Document::CLI::ToSiteOptions.new(input: root, output: out))
    builder = Metanorma::Document::Site::Builder.new(source.collection, documents: source.documents, files: source.files)
    builder.build(out)
    node = builder.instance_variable_get(:@graph).nodes.first
    link = ->(fragment) { Metanorma::Document::Site::LinkResolver::Link.new(target_node: node, fragment: fragment) }
    expect(builder.send(:fragment_missing?, link.call("a"))).to be(false)
    expect(builder.send(:fragment_missing?, link.call("para"))).to be(false)
    expect(builder.send(:fragment_missing?, link.call("absent"))).to be(true)
  end
end
