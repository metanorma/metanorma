# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "tmpdir"

module LazyXmlCompileProbe
  class << self
    attr_accessor :instances
  end

  def initialize(*args, **kwargs)
    super
    (LazyXmlCompileProbe.instances ||= []) << self
  end

  def to_xml
    @lazy_xml_calls ||= []
    @lazy_xml_calls << Thread.current
    super
  end

  def lazy_xml_calls
    @lazy_xml_calls || []
  end
end

Metanorma::Compile::SemanticDocument.prepend(LazyXmlCompileProbe)

RSpec.describe "lazy semantic XML compile guard" do
  let(:source_text) do
    <<~ADOC
      = Lazy XML Test
      :docnumber: 123
      :copyright-year: 2026
      :copyright-holder: Acme

      == Scope
      This is the scope.
    ADOC
  end

  def plan_bridge?
    defined?(Lutaml::Xml::Leptris::PlanSerializer) &&
      Lutaml::Xml::Leptris::PlanSerializer.respond_to?(:call_document)
  end

  def compile(dir, extension_keys)
    source = File.join(dir, "document.adoc")
    File.write(source, source_text)
    LazyXmlCompileProbe.instances = []
    compile = Metanorma::Compile.new
    compile.compile(
      source,
      type: :standoc,
      frontend: :model,
      extension_keys: extension_keys,
      agree_to_terms: true,
      install_fonts: false,
      novalid: true,
    )
    [compile, LazyXmlCompileProbe.instances.last]
  end

  it "renders HTML without materializing semantic XML on the plan lane" do
    skip "LutaML plan document bridge unavailable" unless plan_bridge?
    dir = Dir.mktmpdir("lazy-html")
    begin
      compile, semantic = compile(dir, [:html])

      expect(compile.errors).to be_empty
      expect(File).to exist(File.join(dir, "document.html"))
      expect(semantic.lazy_xml_calls).to be_empty
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "exports semantic XML on a worker concurrently with presentation" do
    skip "LutaML plan document bridge unavailable" unless plan_bridge?
    dir = Dir.mktmpdir("lazy-html-xml")
    begin
      compile, semantic = compile(dir, %i[html xml])

      expect(compile.errors).to be_empty
      expect(File).to exist(File.join(dir, "document.html"))
      expect(File).to exist(File.join(dir, "document.xml"))
      expect(semantic.lazy_xml_calls).not_to be_empty
      expect(semantic.lazy_xml_calls).not_to include(Thread.main)
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end
