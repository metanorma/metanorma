# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"
require "metanorma/docx"

RSpec.describe Metanorma::Docx::Adapter do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                 type="presentation" flavor="standoc">
      <bibdata type="standard">
      <title language="en" type="main">DOCX cache probe</title>
      <docidentifier>T 1</docidentifier>
      <language current="true">en</language>
      <script current="true">Latn</script>
      </bibdata>
      <sections>
      <clause id="c1" displayorder="1">
      <fmt-title depth="1">1.<tab/>Body</fmt-title>
      <p id="p0">Cache sentinel text.</p>
      </clause>
      </sections>
      </metanorma>
    XML
  end
  let(:changed_xml) { xml.sub("Cache sentinel text.", "Changed text.") }
  let(:root_class) { Metanorma::Standoc::Document::Root }

  around do |example|
    Dir.mktmpdir("docx-model-cache") do |dir|
      @dir = dir
      example.run
    end
  end

  # Word rewrites paraId/textId/rsid on every conversion; the document
  # content is what must match.
  def document_xml(path)
    xml = Zip::File.open(path) { |zip| zip.read("word/document.xml") }
    xml.gsub(/\s(?:w14:(?:paraId|textId)|w:rsid\w*)="[^"]*"/, "")
  end

  it "parses once for repeated conversions and writes identical output" do
    cache = Metanorma::Core::PresentationModelCache.new
    first = File.join(@dir, "first.docx")
    second = File.join(@dir, "second.docx")

    described_class.new(model_cache: cache).convert(xml, first)
    described_class.new(model_cache: cache).convert(xml, second)

    expect(document_xml(second)).to eq(document_xml(first))
    expect(document_xml(first)).to include("Cache sentinel text.")
    expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)
  end

  it "produces the same DOCX as an uncached conversion" do
    cache = Metanorma::Core::PresentationModelCache.new
    cached = File.join(@dir, "cached.docx")
    uncached = File.join(@dir, "uncached.docx")
    described_class.new(model_cache: cache).convert(xml, cached)
    Metanorma::Core::PresentationModelCache.with(nil) do
      described_class.new.convert(xml, uncached)
    end

    expect(document_xml(cached)).to eq(document_xml(uncached))
  end

  it "uses the cache bound to the current thread" do
    cache = Metanorma::Core::PresentationModelCache.new
    Metanorma::Core::PresentationModelCache.with(cache) do
      described_class.new.convert(xml, File.join(@dir, "a.docx"))
      described_class.new.convert(xml, File.join(@dir, "b.docx"))
    end

    expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)
  end

  it "parses again and renders the new content when the XML changes" do
    cache = Metanorma::Core::PresentationModelCache.new
    first = File.join(@dir, "first.docx")
    changed = File.join(@dir, "changed.docx")

    described_class.new(model_cache: cache).convert(xml, first)
    described_class.new(model_cache: cache).convert(changed_xml, changed)

    expect(document_xml(changed)).to include("Changed text.")
    expect(document_xml(changed)).not_to include("Cache sentinel text.")
    expect(cache.stats).to eq(entries: 2, hits: 0, misses: 2)
  end

  it "accepts a pre-parsed model through convert_model" do
    preparer = Metanorma::Docx::XmlPreparer.new
    prepared = preparer.prepare(xml)
    model = root_class.from_xml(prepared)
    expected = File.join(@dir, "expected.docx")
    from_model = File.join(@dir, "from_model.docx")
    Metanorma::Core::PresentationModelCache.with(nil) do
      described_class.new.convert(xml, expected)
      described_class.new.convert_model(
        model, from_model, xml: prepared, toc_levels: preparer.toc_levels
      )
    end

    expect(document_xml(from_model)).to eq(document_xml(expected))
  end
end
