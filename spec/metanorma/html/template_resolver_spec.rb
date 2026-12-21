# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/html/template_resolver"

RSpec.describe Metanorma::Html::TemplateResolver do
  around do |example|
    Dir.mktmpdir { |dir| (@dir = dir) && example.run }
  end

  it "finds a template by name" do
    File.write(File.join(@dir, "a.html.liquid"), "x")

    expect(described_class.new([@dir]).resolve("a.html.liquid"))
      .to eq(File.join(File.expand_path(@dir), "a.html.liquid"))
  end

  it "looks a template up on disk once" do
    File.write(File.join(@dir, "a.html.liquid"), "x")
    resolver = described_class.new([@dir])
    resolver.resolve("a.html.liquid")

    allow(File).to receive(:realpath).and_call_original
    resolver.resolve("a.html.liquid")

    expect(File).not_to have_received(:realpath)
  end

  it "does not remember a template that was missing" do
    resolver = described_class.new([@dir])
    expect { resolver.resolve("b.html.liquid") }
      .to raise_error(Liquid::FileSystemError, /No such template/)

    File.write(File.join(@dir, "b.html.liquid"), "x")

    expect(resolver.resolve("b.html.liquid")).to end_with("b.html.liquid")
  end

  it "still refuses a name that is not a template" do
    expect { described_class.new([@dir]).resolve("../a.html.liquid") }
      .to raise_error(Liquid::FileSystemError, /Invalid template name/)
  end
end
