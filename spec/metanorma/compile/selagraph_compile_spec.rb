# frozen_string_literal: true

require "tmpdir"
require_relative "../../spec_helper"

RSpec.describe "Metanorma::Compile Selagraph source" do
  it "compiles a .sel source through the model front end" do
    Dir.mktmpdir do |dir|
      source = File.join(dir, "rice.sel")
      File.write(source, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        This document specifies rice.
      SEL
      compiler = Metanorma::Compile.new(on_error: :return)
      compiler.compile(source,
                       extension_keys: [:html], output_dir: dir,
                       agree_to_terms: true, continue_without_fonts: true,
                       novalid: true)
      expect(compiler.errors).to eq([])
      html = File.join(dir, "rice.html")
      expect(File).to exist(html)
      expect(File.read(html)).to include("This document specifies rice.")
    end
  end

  it "treats the CLI default asciidoc format as a .sel source when the extension is .sel" do
    Dir.mktmpdir do |dir|
      source = File.join(dir, "rice.sel")
      File.write(source, <<~SEL)
        meta {
          mn-document-class: generic
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        This document specifies rice.
      SEL
      compiler = Metanorma::Compile.new(on_error: :return)
      compiler.compile(source, format: :asciidoc,
                       extension_keys: [:html], output_dir: dir,
                       agree_to_terms: true, continue_without_fonts: true,
                       novalid: true)
      expect(compiler.errors).to eq([])
      expect(File.read(File.join(dir, "rice.html")))
        .to include("This document specifies rice.")
    end
  end
end
