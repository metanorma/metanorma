# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Compile, "model front end" do
  let(:source_text) do
    <<~ADOC
      = Ceradoc Test
      :docnumber: 123
      :copyright-year: 2026
      :copyright-holder: Acme

      == Scope
      This is the scope.

      == Clause
      A paragraph with *bold* text.
    ADOC
  end

  def compile_model(type, dir, extension_keys: [:html])
    source = File.join(dir, "document.adoc")
    File.write(source, source_text)
    compile = Metanorma::Compile.new
    compile.compile(
      source,
      type: type,
      frontend: :model,
      extension_keys: extension_keys,
      agree_to_terms: true,
      install_fonts: false,
    )
    compile
  end

  it "compiles AsciiDoc through the document model builder to HTML" do
    dir = Dir.mktmpdir("model-compile")
    begin
      compile = compile_model(:standoc, dir)

      html = File.join(dir, "document.html")
      expect(compile.errors).to be_empty
      expect(File).to exist(html)
      expect(File.read(html)).to include("Ceradoc Test")
      expect(File.read(html)).to include("This is the scope.")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "compiles the generic flavor through the model front end" do
    dir = Dir.mktmpdir("model-generic")
    begin
      compile = compile_model(:generic, dir, extension_keys: [:xml])

      xml = File.join(dir, "document.xml")
      expect(compile.errors).to be_empty
      expect(File).to exist(xml)
      expect(File.read(xml)).to include("<metanorma")
      expect(File.read(xml)).to include("Ceradoc Test")
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  {
    "metanorma-iso" => :iso,
    "metanorma-iho" => :iho,
    "metanorma-ribose" => :ribose,
    "metanorma-pdfa" => :pdfa,
  }.each do |gem_name, flavor|
    it "compiles the #{flavor} flavor through the model front end" do
      skip "#{gem_name} is not in this bundle: the flavor is " \
           "consumer-declared" unless
        LegacySpecSandbox.flavour_in_bundle?(gem_name)
      dir = Dir.mktmpdir("model-#{flavor}")
      begin
        compile = compile_model(flavor, dir, extension_keys: [:xml])

        xml = File.join(dir, "document.xml")
        expect(compile.errors).to be_empty
        expect(File).to exist(xml)
        expect(File.read(xml)).to include("<metanorma")
        expect(File.read(xml)).to include("Ceradoc Test")
      ensure
        FileUtils.rm_rf(dir)
      end
    end
  end
end
