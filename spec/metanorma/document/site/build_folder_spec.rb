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

  def build(manifest: nil, input: root)
    described_class.build(
      Metanorma::Document::CLI::ToSiteOptions.new(input: input, output: out, manifest: manifest),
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
