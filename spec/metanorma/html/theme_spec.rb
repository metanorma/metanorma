# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe Metanorma::Html::Theme do
  around do |example|
    saved = Metanorma::Context.current
    Metanorma::Context.current = Metanorma::Context.new
    example.run
  ensure
    Metanorma::Context.current = saved
  end

  it "keeps one cache entry per theme and Context" do
    first = described_class.load("iso")
    second = described_class.load("iso")

    expect(Metanorma::Context.current.fetch(:metanorma_html_theme_cache).size)
      .to eq(1)
    expect(second).not_to equal(first)
    expect(second.primary).to eq(first.primary)
  end

  it "keeps the cached theme free of per-render font mutations" do
    first = described_class.load("iso")
    default_body = first.font_body
    first.font_body = "Probe Serif"

    expect(described_class.load("iso").font_body).to eq(default_body)
  end

  it "keys the cache per Context" do
    current = Metanorma::Context.current
    described_class.load("iso")
    first_cache = current.fetch(:metanorma_html_theme_cache)

    Metanorma::Context.current = Metanorma::Context.new
    described_class.load("iso")
    second_cache = Metanorma::Context.current
      .fetch(:metanorma_html_theme_cache)

    expect(second_cache).not_to equal(first_cache)
    expect(second_cache.keys).to eq(first_cache.keys)
  end

  it "loads an inherited theme through the cache" do
    theme = described_class.load("evs")

    expect(theme.accent).to eq("#184E9E")
    expect(theme.primary).to eq(described_class.load("iso").primary)
  end

  it "rejects an invalid theme name" do
    expect { described_class.load("Bad Name") }
      .to raise_error(ArgumentError, /Invalid theme name/)
  end

  it "rejects an unknown theme" do
    expect { described_class.load("no-such-theme") }
      .to raise_error(ArgumentError, /Unknown HTML theme/)
  end
end
