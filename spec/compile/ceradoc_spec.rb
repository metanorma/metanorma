# frozen_string_literal: true

require_relative "../spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Compile, "Ceradoc front end" do
  it "compiles AsciiDoc through Ceradoc and the document model to HTML" do
    dir = Dir.mktmpdir("ceradoc-compile")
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
        frontend: :ceradoc,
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
