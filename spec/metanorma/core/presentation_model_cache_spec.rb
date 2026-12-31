# frozen_string_literal: true

require "spec_helper"
require "metanorma/core/document_html_converter"

RSpec.describe Metanorma::Core::PresentationModelCache do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                 type="presentation" flavor="standoc">
      <bibdata type="standard">
      <title language="en" type="main">Cache probe</title>
      <docidentifier>T 1</docidentifier>
      <language current="true">en</language>
      <script current="true">Latn</script>
      </bibdata>
      <sections>
      <clause id="scope" displayorder="1">
      <fmt-title depth="1">1.<tab/>Scope</fmt-title>
      <p id="p1">Cache sentinel text.</p>
      </clause>
      </sections>
      </metanorma>
    XML
  end
  let(:changed_xml) { xml.sub("Cache sentinel text.", "Changed text.") }
  let(:root_class) { Metanorma::Standoc::Document::Root }

  describe "#fetch" do
    it "parses once per XML digest and model class and serves the same model" do
      cache = described_class.new
      first = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      second = cache.fetch_model(xml, root_class) { raise "XML parsed again" }

      expect(second).to equal(first)
      expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)
    end

    it "keys entries by the model root class as well as the XML digest" do
      cache = described_class.new
      standoc = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      generic = cache.fetch_model(xml, Metanorma::Generic::Document::Root) do
        Metanorma::Generic::Document::Root.from_xml(xml)
      end
      expect(generic).not_to equal(standoc)
      expect(generic).not_to be_a(root_class)
      expect(cache.stats).to eq(entries: 2, hits: 0, misses: 2)
    end

    it "parses again when the XML changes" do
      cache = described_class.new
      first = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      second = cache.fetch_model(changed_xml, root_class) do
        root_class.from_xml(changed_xml)
      end

      expect(second).not_to equal(first)
      expect(second.to_xml).to include("Changed text.")
      expect(cache.stats).to eq(entries: 2, hits: 0, misses: 2)
    end

    it "parses once for threads racing on the same XML and class" do
      cache = described_class.new
      gate = Queue.new
      threads = Array.new(4) do
        Thread.new do
          gate.pop
          cache.fetch_model(xml, root_class) do
            root_class.from_xml(xml)
          end
        end
      end
      4.times { gate << true }
      models = threads.map(&:value)

      expect(models.uniq(&:object_id).size).to eq(1)
      expect(cache.stats).to eq(entries: 1, hits: 3, misses: 1)
    end

    it "does not cache a failed parse" do
      cache = described_class.new
      expect { cache.fetch_model(xml, root_class) { raise "parse failed" } }
        .to raise_error(RuntimeError, "parse failed")
      expect(cache.size).to eq(0)

      model = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      expect(model).to be_a(root_class)
      expect(cache.stats).to eq(entries: 1, hits: 0, misses: 1)
    end
  end

  describe "#clear" do
    it "drops cached models so the next fetch parses again" do
      cache = described_class.new
      first = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      cache.clear
      expect(cache.size).to eq(0)

      second = cache.fetch_model(xml, root_class) { root_class.from_xml(xml) }
      expect(second).not_to equal(first)
      expect(cache.stats).to eq(entries: 1, hits: 0, misses: 2)
    end
  end

  describe ".with" do
    it "binds the cache to the current thread and restores the previous one" do
      previous = described_class.current
      cache = described_class.new

      described_class.with(cache) do
        expect(described_class.current).to equal(cache)
      end
      expect(described_class.current).to equal(previous)
    end
  end

  describe "DocumentHtmlConverter" do
    let(:cache) { described_class.new }
    let(:converter) do
      Metanorma::Core::DocumentHtmlConverter.new(:standoc, model_cache: cache)
    end

    def html(document = xml)
      converter.convert("unused.presentation.xml", document, true)
    end

    it "reuses the cached model for repeated conversions" do
      first = html
      second = html

      expect(second).to eq(first)
      expect(first).to include("Cache sentinel text.")
      expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)
    end

    it "produces the same HTML as an uncached conversion" do
      cached = html
      uncached = described_class.with(nil) do
        Metanorma::Core::DocumentHtmlConverter.new(:standoc)
          .convert("unused.presentation.xml", xml, true)
      end

      expect(cached).to eq(uncached)
    end

    it "accepts a pre-parsed model without parsing the XML" do
      expected = described_class.with(nil) do
        Metanorma::Core::DocumentHtmlConverter.new(:standoc)
          .convert("unused.presentation.xml", xml, true)
      end
      model = root_class.from_xml(xml)
      fresh = described_class.new
      converter = Metanorma::Core::DocumentHtmlConverter.new(:standoc,
                                                             model_cache: fresh)
      from_model = converter.convert("unused.presentation.xml", xml, true,
                                     model: model)

      expect(from_model).to eq(expected)
      expect(fresh.stats).to eq(entries: 0, hits: 0, misses: 0)
    end

    it "parses again and renders the new content when the XML changes" do
      html(xml)
      out = html(changed_xml)

      expect(out).to include("Changed text.")
      expect(out).not_to include("Cache sentinel text.")
      expect(cache.stats).to eq(entries: 2, hits: 0, misses: 2)
    end
  end
end
