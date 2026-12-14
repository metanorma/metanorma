# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "yaml"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# A build folder as suma leaves it (documents/<member>/<name>.presentation.xml,
# members linked by relative file paths), invented content throughout.
RSpec.describe Metanorma::Document::Site::CollectionLoader, ".build on a build folder" do
  let(:root) { Dir.mktmpdir("site-folder") }
  let(:out) { Dir.mktmpdir("site-folder-out") }

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(out)
  end

  def member(dir, name, body)
    path = File.join(root, "documents", dir, "#{name}.presentation.xml")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, <<~XML)
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Member #{dir}</title></bibdata>
        <sections>#{body}</sections>
      </metanorma>
    XML
  end

  def build(manifest: nil, check: nil, jobs: nil, input: root)
    described_class.build(
      Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: out, manifest: manifest,
                                                  check: check, jobs: jobs),
    )
  end

  before do
    member("part-10", "document.1", <<~XML)
      <clause id="a"><title>A</title><p>See <xref target="../part-2/document.html#b">b</xref>,
      <link target="../part-2/document.html#b">link</link> and <xref target="../part-2/document.html#gone">gone</xref>.</p></clause>
    XML
    member("part-2", "document", %(<clause id="b"><title>B</title><p>Back to <link target="../part-10/document.1.html#a">a</link>.</p></clause>))
  end

  it "builds every documents/<member> and resolves file-path links between members" do
    report = build
    page_a = File.read(File.join(out, "part-10/clauses/1.html"))
    page_b = File.read(File.join(out, "part-2/clauses/1.html"))
    expect(page_a).to include('href="../../part-2/clauses/1.html#b"')
    expect(page_b).to include('href="../../part-10/clauses/1.html#a"')
    expect(report.links[:cross_document]).to eq(3)
    expect(report.missing_links).to eq(["part-10: ../part-2/document.html#gone"])
  end

  it "checks the same gate without writing pages" do
    member("part-3", "document", <<~XML)
      <clause id="c"><title>C</title><p><xref target="part-2">doc</xref>, <xref target="part-2#b">there</xref>,
      <xref target="part-2#nowhere">lost</xref>, <eref bibitemid="Other 1">cited</eref>.</p></clause>
    XML
    full = build.to_h
    FileUtils.remove_entry(out)

    checked = build(check: true, jobs: 2).to_h

    expect(checked.delete(:failed_members)).to eq([])
    expect(checked).to eq(full)
    expect(Dir.children(out)).to eq(["site-report.json"])
  end

  it "fails the check for a member it cannot render and checks the rest" do
    allow(described_class).to receive(:parse).and_call_original
    allow(described_class).to receive(:parse).with(/part-2/, anything).and_raise(ArgumentError)

    report = build(check: true)

    expect(report.failed_members).to eq([{ document: "part-2", error: "ArgumentError" }])
    expect(report.gate[:reasons]).to include("1 failed members")
    expect(report.documents.keys).to eq(["part-10"])
  end

  it "reads documents/ when the build's collection file names semantic XML" do
    File.write(File.join(root, "collection.presentation.xml"), <<~XML)
      <metanorma-collection xmlns="http://metanorma.org"><entry>
        <entry target="doc0" fileref="documents/part-10/document.xml"/>
        <entry target="doc1" attachment="true" fileref="plain_schemas/a.exp"/>
      </entry></metanorma-collection>
    XML

    expect(build.documents.keys).to eq(["part-2", "part-10"])
  end

  it "orders members by the manifest and titles the cover from it" do
    manifest = File.join(root, "collection-output.yaml")
    File.write(manifest, {
      "manifest" => { "title" => "Invented set",
                      "entry" => [{ "file" => "documents/part-2/collection.yml" },
                                  { "file" => "documents/part-10/collection.yml" }] },
    }.to_yaml)
    build(manifest: manifest)
    index = File.read(File.join(out, "index.html"))
    expect(index).to include("<h1>Invented set</h1>")
    expect(index.index("part-2/")).to be < index.index("part-10/")
  end

  it "sorts members by number without a manifest" do
    build
    index = File.read(File.join(out, "index.html"))
    expect(index.index("part-2/")).to be < index.index("part-10/")
  end

  it "uses the manifest title whether the collection is loaded by folder or file" do
    collection = File.join(root, "collection.presentation.xml")
    File.write(collection, <<~XML)
      <metanorma-collection xmlns="http://metanorma.org">
        <entry>
          <entry target="doc000" fileref="documents/part-2/document.presentation.xml"/>
          <entry target="doc001" fileref="documents/part-10/document.1.presentation.xml"/>
        </entry>
      </metanorma-collection>
    XML
    manifest = File.join(root, "collection-output.yaml")
    File.write(manifest, { "manifest" => { "title" => "Manifest title" } }.to_yaml)

    [collection, root].each do |input|
      build(input: input, manifest: manifest)
      page = Nokogiri::HTML(File.read(File.join(out, "index.html")))
      expect(page.at_css("h1").text).to eq("Manifest title")
    end
  end
end
