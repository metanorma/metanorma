# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/input/header"

RSpec.describe Metanorma::Document::Builder::Source::ParseHandoff do
  let(:source) do
    "= Example\n:a: b\n\n== Scope\n\nBody with <<target>>.\n"
  end
  let(:base_dir) { "/tmp/metanorma-parse-handoff" }
  let(:docfile) { File.join(base_dir, "document.adoc") }
  let(:options) do
    {
      format: :asciidoc,
      base_dir: base_dir,
      resolve_includes: true,
      docfile: docfile,
      literal_note_recovery: true,
    }
  end
  let(:core) { Ceradoc.parse(source, format: :asciidoc) }

  before { described_class.clear! }
  after { described_class.clear! }

  def compile_novalid_source(text)
    header, rest = Metanorma::Input::Header.header(text)
    lines = header.split("\n")
    lines << ":novalid:"
    "#{lines.join("\n")}\n\n#{rest}"
  end

  it "returns the registered CoreModel for the same content-addressed parse" do
    described_class.register(source: source, model: core, **options)

    expect(described_class.fetch(source: source, **options)).to equal(core)
    expect(described_class.handed_off?(core)).to be(true)
  end

  it "does not reuse a model for different source bytes or parse options" do
    described_class.register(source: source, model: core, **options)

    expect(described_class.fetch(source: "#{source}extra\n", **options))
      .to be_nil
    expect(described_class.fetch(source: source, **options.merge(resolve_includes: false)))
      .to be_nil
    expect(described_class.fetch(source: source, **options.merge(base_dir: "/tmp/other")))
      .to be_nil
  end

  it "matches the compile model query with the appended novalid header entry" do
    described_class.register(source: source, model: core, **options)

    query = compile_novalid_source(source)
    expect(described_class.fetch(source: query, **options)).to equal(core)
  end

  it "matches a source whose header ends with a comment block" do
    text = "= Example\n:a: b\n\n////\ncomment\n////\n\nBody.\n"
    model = Ceradoc.parse(text, format: :asciidoc)
    described_class.register(source: text, model: model, **options)

    expect(described_class.fetch(source: compile_novalid_source(text), **options))
      .to equal(model)
  end

  it "registers a marked model for the exact compile query" do
    described_class.register(source: source, model: core, **options)
    described_class.clear!

    expect(described_class.register_for_compile(
             core, source: compile_novalid_source(source), **options,
           )).to equal(core)
    expect(described_class.fetch(source: compile_novalid_source(source), **options))
      .to equal(core)
  end

  it "rejects registering a marked model for a different source or options" do
    described_class.register(source: source, model: core, **options)
    described_class.clear!

    expect(described_class.register_for_compile(
             core, source: "#{source}different\n", **options,
           )).to be_nil
    expect(described_class.register_for_compile(
             core, source: source, **options.merge(base_dir: "/tmp/other"),
           )).to be_nil
    expect(described_class.fetch(source: source, **options)).to be_nil
  end

  it "adopts a handed-off model on the current Ractor" do
    described_class.register(source: source, model: core, **options)
    described_class.clear!

    expect(described_class.adopt(core)).to equal(core)
    expect(described_class.fetch(source: source, **options)).to equal(core)
  end

  it "exports a marked model to a directory read by another Ractor" do
    described_class.register(source: source, model: core, **options)
    Dir.mktmpdir("parse-handoff-export") do |export_dir|
      key = described_class.export_for_compile(
        core, dir: export_dir, source: source, **options,
      )
      expect(key).to be_a(String)
      expect(File.file?(File.join(export_dir, "#{key}.bin"))).to be(true)
      described_class.clear!

      expect(described_class.fetch(source: source, **options)).to be_nil
      loaded = described_class.with_directory(export_dir) do
        described_class.fetch(source: source, **options)
      end
      expect(loaded).to be_a(Ceradoc::CoreModel::DocumentElement)
      expect(loaded.to_yaml).to eq(core.to_yaml)
      expect(described_class.handed_off?(loaded)).to be(true)
    end
  end

  it "lets Source.parse consume the handoff without parsing AsciiDoc again" do
    parsed = Metanorma::Document::Builder::Source.parse(
      source, handoff: true, **options,
    )
    expect(described_class.handed_off?(parsed)).to be(true)

    expect(Metanorma::Document::Builder::Source::AsciiDoc)
      .not_to receive(:parse)
    cached = Metanorma::Document::Builder::Source.parse(
      compile_novalid_source(source), **options,
    )
    expect(cached).to equal(parsed)
  end

  it "falls back to a fresh parse when no handoff matches" do
    parsed = Metanorma::Document::Builder::Source.parse(
      "#{source}different\n", **options,
    )
    expect(parsed).to be_a(Ceradoc::CoreModel::DocumentElement)
    expect(described_class.fetch(source: "#{source}different\n", **options))
      .to be_nil
  end

  it "keys the handoff by included file contents so an include change re-parses" do
    Dir.mktmpdir("parse-handoff-includes") do |dir|
      docfile = File.join(dir, "document.adoc")
      section = File.join(dir, "section.adoc")
      File.write(docfile, "= Example\n\ninclude::section.adoc[]\n")
      File.write(section, "== Section\n\nFirst text.\n")
      source_text = File.read(docfile)
      include_options = options.merge(base_dir: dir, docfile: docfile)

      parsed = Metanorma::Document::Builder::Source.parse(
        source_text, handoff: true, **include_options,
      )
      expect(described_class.fetch(source: source_text, **include_options))
        .to equal(parsed)
      expect(described_class.fetch(
               source: compile_novalid_source(source_text), **include_options,
             )).to equal(parsed)

      File.write(section, "== Section\n\nChanged text.\n")
      expect(described_class.fetch(source: source_text, **include_options))
        .to be_nil

      changed = Metanorma::Document::Builder::Source.parse(
        source_text, **include_options,
      )
      expect(changed.to_yaml).to include("Changed text.")
      expect(changed.to_yaml).not_to include("First text.")
    end
  end
end
