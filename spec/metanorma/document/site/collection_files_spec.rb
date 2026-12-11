# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "json"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Files of a build folder that sit beside the documents (schema pages, plain
# schemas, attachments) and the links that point at them; invented content.
RSpec.describe Metanorma::Document::Site::CollectionLoader, ".build with files beside the documents" do
  let(:root) { Dir.mktmpdir("site-files") }
  let(:out) { Dir.mktmpdir("site-files-out") }
  let(:report) do
    described_class.build(Metanorma::Document::CLI::ToSiteOptions.new(input: root, output: out))
  end

  after do
    FileUtils.remove_entry(root)
    FileUtils.remove_entry(out)
  end

  def put(path, content)
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  before do
    put("documents/m1/document.presentation.xml", <<~XML)
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>Member one</title></bibdata>
        <sections><clause id="a"><title>A</title>
          <p><link target="../../schema_docs/s1/doc_s1.html">schema page</link>
          <link target="../../plain_schemas/s1/s1.exp">plain</link>
          <link target="../../schema_docs/none.html">nothing</link></p></clause></sections>
      </metanorma>
    XML
    put("documents/m1/document.html", "<html>old page</html>")
    put("index.html", "<html>old cover</html>")
    put("schema_docs/s1/doc_s1.html", %(<html><a href="../s2/doc_s2.html">s2</a> <a href="../gone.html">x</a> <a href="../../documents/m1/document.html">m</a> <a href="https://example.org/">e</a><script>h = '<a href="' + url + '#top">';</script></html>))
    put("schema_docs/s2/doc_s2.html", "<html>two</html>")
    put("plain_schemas/s1/s1.exp", "SCHEMA s1; END_SCHEMA;")
  end

  it "copies the schema pages and plain schemas and points links at the copies" do
    report
    expect(File.read(File.join(out, "m1/clauses/1.html")))
      .to include('href="../../schema_docs/s1/doc_s1.html"', 'href="../../plain_schemas/s1/s1.exp"')
    expect(File.read(File.join(out, "plain_schemas/s1/s1.exp"))).to eq("SCHEMA s1; END_SCHEMA;")
    expect(File).to exist(File.join(out, "schema_docs/s2/doc_s2.html"))
    expect(report.carried_files).to eq("schema_docs" => 2, "plain_schemas" => 1)
  end

  it "reports links to files that do not exist and links inside carried pages that break" do
    expect(report.missing_files).to eq(["m1: ../../schema_docs/none.html"])
    expect(report.carried_broken_links).to contain_exactly(
      "schema_docs/s1/doc_s1.html: ../gone.html",
      "schema_docs/s1/doc_s1.html: ../../documents/m1/document.html",
    )
    expect(report).to be_failed
  end

  it "lists what it leaves out, with a reason, and lists carried files on the cover" do
    report
    expect(report.not_carried.map { |entry| entry[:path] })
      .to contain_exactly("index.html", "documents/m1/document.html")
    expect(report.not_carried).to all(include(:reason))
    cover = File.read(File.join(out, "index.html"))
    expect(cover).to include('href="schema_docs/s1/doc_s1.html"', 'href="plain_schemas/s1/s1.exp"')
    expect(JSON.parse(File.read(File.join(out, "site-report.json")))).to include("carried_files", "not_carried")
  end
end
