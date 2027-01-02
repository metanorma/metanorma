# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe "HTML-only presentation XML artifact" do
  let(:source_text) do
    <<~ADOC
      = HTML Only Test
      :docnumber: 123
      :copyright-year: 2026
      :copyright-holder: Acme

      == Scope
      This is the scope.
    ADOC
  end

  def compile(dir, extension_keys)
    source = File.join(dir, "document.adoc")
    File.write(source, source_text)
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
    compile
  end

  it "skips the presentation XML artifact when only HTML is requested" do
    dir = Dir.mktmpdir("html-only-artifact")
    begin
      compile = compile(dir, [:html])

      expect(compile.errors).to be_empty
      expect(File).to exist(File.join(dir, "document.html"))
      expect(File).not_to exist(File.join(dir, "document.presentation.xml"))
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  it "keeps the presentation XML artifact when another output needs it" do
    dir = Dir.mktmpdir("html-xml-artifact")
    begin
      compile = compile(dir, %i[html xml])

      expect(compile.errors).to be_empty
      expect(File).to exist(File.join(dir, "document.html"))
      expect(File).to exist(File.join(dir, "document.xml"))
      expect(File).to exist(File.join(dir, "document.presentation.xml"))
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end
