# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

# rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe Metanorma::Html::AssetPipeline do
  around do |example|
    saved = Metanorma::Context.current
    Metanorma::Context.current = Metanorma::Context.new
    example.run
  ensure
    Metanorma::Context.current = saved
  end

  it "reuses the compiled CSS and JS within a Context" do
    pipeline = described_class.new
    js = pipeline.compile_js
    css = pipeline.compile_css
    defaults = pipeline.compile_defaults_css

    expect(pipeline.compile_js).to equal(js)
    expect(pipeline.compile_css).to equal(css)
    expect(pipeline.compile_defaults_css).to equal(defaults)
    expect(css.start_with?(defaults)).to be(true)
    expect(js).to include("window.MetanormaReader")
    expect(css).to include(".doc-header")
  end

  it "keys the compiled assets by the requested modules" do
    pipeline = described_class.new
    full = pipeline.compile_css
    components = pipeline.compile_css(components_only: true)
    no_defaults = pipeline.compile_css(defaults: false)
    flavored = pipeline.compile_css(flavor_css: "iso")

    expect(components).not_to equal(full)
    expect(components).not_to include("/* === Reset & Base === */")
    expect(no_defaults).not_to equal(full)
    expect(no_defaults).not_to include("--radius-sm: 8px")
    expect(flavored).not_to equal(full)
    expect(pipeline.compile_css(components_only: true)).to equal(components)
    expect(pipeline.compile_css(defaults: false)).to equal(no_defaults)
    expect(pipeline.compile_css(flavor_css: "iso")).to equal(flavored)
  end

  it "keeps compiled assets per Context" do
    css = described_class.new.compile_css
    Metanorma::Context.current = Metanorma::Context.new
    second = described_class.new.compile_css

    expect(second).to eq(css)
    expect(second).not_to equal(css)
  end
end
