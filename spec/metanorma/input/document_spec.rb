# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "leptris"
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

  def plan_serializer_available?
    defined?(Lutaml::Xml::Leptris::PlanSerializer) &&
      Lutaml::Xml::Leptris::PlanSerializer.respond_to?(:call_document)
  end

  it "builds the model then validates a disposable DOM copy" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    document = described_class.new
    root, converter = document.build(source, "document.adoc", :standoc)

    expect(root).to be_a(Metanorma::Standoc::Document::Root)
    xml = document.serialize(root)
    expect(xml).to include(">Scope</title>")

    native = Leptris::XML.parse(xml)
    before = native.to_xml(indent: 0)
    document.validate_native(converter, native)

    expect(native.to_xml(indent: 0)).to eq(before)
  end

  it "returns the model as a wrapped DOM document" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    dom = described_class.new.build_document(
      source, "document.adoc", :standoc, type: :standoc
    )

    expect(dom.at("//xmlns:bibdata")).not_to be_nil
    expect(dom.xpath("//xmlns:clause/xmlns:title").map(&:text))
      .to include("Scope")
    expect(dom.to_xml).to include("Hello <strong>world</strong>.")
  end

  it "wraps the plan serializer document without serializing the model" do
    skip "LutaML plan serializer bridge is not available" unless
      plan_serializer_available?

    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    klass = Class.new(described_class) do
      attr_accessor :serialized

      def serialize(root)
        self.serialized = true
        super
      end
    end
    document = klass.new
    dom = document.build_document(
      source, "document.adoc", :standoc, type: :standoc
    )

    expect(dom.at("//xmlns:bibdata")).not_to be_nil
    expect(document.serialized).to be_nil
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
