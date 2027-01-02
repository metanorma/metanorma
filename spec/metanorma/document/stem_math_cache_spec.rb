# frozen_string_literal: true

require_relative "../../spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Document::StemMathCache do
  let(:key) { ["asciimath", "false", "a+b"] }

  around do |example|
    previous = ENV[described_class::ENV_KEY]
    Dir.mktmpdir("stem-math-cache") do |dir|
      ENV[described_class::ENV_KEY] = dir
      example.run
    ensure
      ENV[described_class::ENV_KEY] = previous
    end
  end

  it "passes through without writing when no cache directory is configured" do
    ENV.delete(described_class::ENV_KEY)
    calls = 0

    value = described_class.fetch(key) do
      calls += 1
      "<math>first</math>"
    end

    expect(value).to eq("<math>first</math>")
    expect(calls).to eq(1)
  end

  it "reuses the stored fragment and leaves no temporary files behind" do
    calls = 0
    first = described_class.fetch(key) do
      calls += 1
      "<math>first</math>"
    end
    second = described_class.fetch(key) do
      calls += 1
      "<math>second</math>"
    end
    dir = described_class.cache_dir

    expect(first).to eq("<math>first</math>")
    expect(second).to eq(first)
    expect(calls).to eq(1)
    expect(Dir.glob(File.join(dir, "*.mathml")).size).to eq(1)
    expect(Dir.glob(File.join(dir, "*.tmp"))).to be_empty
  end

  it "keys the cache by notation, block flag and source text" do
    filenames = [
      ["asciimath", "false", "a+b"],
      ["asciimath", "true", "a+b"],
      ["latex", "false", "a+b"],
    ].map { |cache_key| described_class.filename(cache_key) }

    expect(filenames.uniq.size).to eq(3)
  end

  it "includes every key component in the cache filename" do
    first = described_class.filename(
      ["rendered-math-xml-v1", "RenderedMathElement", :mml_v3, 1, ""],
    )
    second = described_class.filename(
      ["rendered-math-xml-v1", "RenderedMathElement", :mml_v3, 2, ""],
    )

    expect(first).not_to eq(second)
  end

  it "prefetches missing fragments in worker processes" do
    skip "fork unavailable" unless Process.respond_to?(:fork)

    keys = (1..4).map { |i| ["asciimath", "false", "x+#{i}"] }
    described_class.prefetch(keys, jobs: 2, min_entries: 2) do |key|
      "fragment:#{key.last}"
    end
    dir = described_class.cache_dir

    expect(Dir.glob(File.join(dir, "*.mathml")).size).to eq(4)
    expect(described_class.fetch(keys.first) { raise "cache miss" })
      .to eq("fragment:x+1")
  end
end
