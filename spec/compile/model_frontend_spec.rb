# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Compile, "model front end" do
  it "compiles AsciiDoc through the document model builder to HTML" do
    dir = Dir.mktmpdir("model-compile")
    source = File.join(dir, "document.adoc")
    File.write(source, <<~ADOC)
      = Ceradoc Test
      :docnumber: 123
      :copyright-year: 2026
      :copyright-holder: Acme

      == Scope
      This is the scope.

      == Clause
      A paragraph with *bold* text.
    ADOC

    begin
      compile = Metanorma::Compile.new
      compile.compile(
        source,
        type: :standoc,
        frontend: :model,
        extension_keys: [:html],
        agree_to_terms: true,
        install_fonts: false,
      )

      html = File.join(dir, "document.html")
      expect(compile.errors).to be_empty
      expect(File).to exist(html)
      expect(File.read(html)).to include("Ceradoc Test")
      expect(File.read(html)).to include("This is the scope.")
    ensure
      FileUtils.rm_rf(dir)
    end
  end
end
