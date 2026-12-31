# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Input::Document do
  def process(source)
    described_class.new.process(source, "document.adoc", :standoc)
  end

  it "serializes the built document model" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = process(source)

    expect(out).to include("<bibdata")
    expect(out).to include(">Example</title>")
    expect(out).to include(">Scope</title>")
    expect(out).to include("<strong>world</strong>")
  end

  it "serializes without inserting formatting whitespace between elements" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = process(source)

    expect(out.lines.size).to eq(2)
  end

  it "uses the flavor model root when the flavor is registered" do
    expect(Metanorma::Document::Builder.root_class_for(:standoc))
      .to eq(Metanorma::Standoc::Document::Root)
  end

  it "runs the flavor validation over the serialized model" do
    dir = Dir.mktmpdir("model-validate")
    source = "= Example\n\n== Scope\n\nSee <<missing>>.\n"
    log = Metanorma::Utils::Log.new
    begin
      expect do
        Dir.chdir(dir) do
          described_class.new.process(source, File.join(dir, "document.adoc"),
                                      :standoc, log: log)
        end
      end.to raise_error(SystemExit)
      expect(log.messages.join("\n")).to include(
        "Crossreference target missing is undefined",
      )
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "skips validation when the document sets novalid" do
    source = "= Example\n:novalid:\n\n== Scope\n\nSee <<missing>>.\n"
    out = process(source)

    expect(out).to include("<metanorma")
  end

  it "builds through the flavor converter without calling Asciidoctor" do
    stub_const("Asciidoctor", Module.new do
      def self.const_missing(name)
        raise "model front end referenced Asciidoctor::#{name}"
      end
    end)
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = process(source)

    expect(out).to include(">Example</title>")
  end
end
