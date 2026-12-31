# frozen_string_literal: true

require "spec_helper"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe IsoDoc::I18n do # rubocop:disable RSpec/SpecFilePathFormat
  around do |example|
    saved = Metanorma::Context.current
    Metanorma::Context.current = Metanorma::Context.new
    example.run
  ensure
    Metanorma::Context.current = saved
  end

  def cache
    Metanorma::Context.current.fetch(:isodoc_i18n_packs)
  end

  it "caches the processed pack by i18nyaml content and deep-copies labels" do
    Dir.mktmpdir("i18n-pack-cache") do |dir|
      path = File.join(dir, "labels.yaml")
      content = <<~YAML
        text: cached text
        nested:
          key: original
        list:
          - one
      YAML
      File.write(path, content)

      first = described_class.new("en", "Latn", i18nyaml: path)
      expect(first.get["text"]).to eq("cached text")
      expect(cache.size).to eq(1)

      # A second instance with the same content shares the cached pack.
      second = described_class.new("en", "Latn", i18nyaml: path)
      expect(second.get["text"]).to eq("cached text")
      expect(cache.size).to eq(1)

      # Mutating one instance's labels leaves the cached pack untouched.
      first.set("text", "mutated")
      first.get["nested"]["key"] = "changed"
      first.get["list"] << "two"
      third = described_class.new("en", "Latn", i18nyaml: path)
      expect(third.get["text"]).to eq("cached text")
      expect(third.get["nested"]["key"]).to eq("original")
      expect(third.get["list"]).to eq(["one"])

      # Rewriting identical content keeps the same cache entry.
      File.write(path, content)
      described_class.new("en", "Latn", i18nyaml: path)
      expect(cache.size).to eq(1)

      # Different content is a new cache entry and a new pack.
      File.write(path, "text: updated text\n")
      fourth = described_class.new("en", "Latn", i18nyaml: path)
      expect(fourth.get["text"]).to eq("updated text")
      expect(cache.size).to eq(2)
    end
  end

  it "caches i18nhash packs and deep-copies them per instance" do
    layer = { "text" => "hash text", "nested" => { "key" => "original" } }
    first = described_class.new("en", "Latn", i18nhash: layer)
    second = described_class.new("en", "Latn", i18nhash: layer)

    expect(second.get["text"]).to eq("hash text")
    expect(cache.size).to eq(1)

    first.merge({ "text" => "changed" })
    expect(described_class.new("en", "Latn", i18nhash: layer).get["text"])
      .to eq("hash text")
  end

  it "keys packs by language, script and punctuation binding" do
    en = described_class.new("en", "Latn")
    zh = described_class.new("zh", "Hans")
    jis = described_class.new(
      "ja", "Jpan", punctuation: { profile: "jpn-Jpan", variant: "jis" }
    )
    koumbun = described_class.new(
      "ja", "Jpan", punctuation: { profile: "jpn-Jpan", variant: "koumbun" }
    )

    expect(en.get["edition"]).to eq("edition")
    expect(zh.get["edition"]).to eq("版")
    expect(jis.get.dig("punct", "comma")).to eq("，")
    expect(koumbun.get.dig("punct", "comma")).to eq("、")
    expect(cache.size).to eq(4)
  end

  it "keeps the pack cache per Context" do
    current = Metanorma::Context.current
    described_class.new("en", "Latn")
    first_cache = current.fetch(:isodoc_i18n_packs)

    Metanorma::Context.current = Metanorma::Context.new
    described_class.new("en", "Latn")
    second_cache = Metanorma::Context.current.fetch(:isodoc_i18n_packs)

    expect(second_cache).not_to equal(first_cache)
    expect(second_cache.keys).to eq(first_cache.keys)
  end
end
