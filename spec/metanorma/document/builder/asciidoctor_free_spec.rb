# frozen_string_literal: true

require_relative "../../../spec_helper"
require "open3"
require "rbconfig"

RSpec.describe "model front-end build path without Asciidoctor" do
  let(:project_root) { File.expand_path("../../../..", __dir__) }
  let(:lib_dir) { File.join(project_root, "lib") }

  it "loads its files and builds a document without loading Asciidoctor" do
    script = <<~'RUBY'
      require "metanorma/input"
      require "metanorma/document/builder"
      require "metanorma/document/builder/flavor_converter"
      require "metanorma/standoc"
      require "metanorma/generic"

      header, = Metanorma::Input::Asciidoc.new.header(
        "= Example\n:docnumber: 1\n\nBody.\n",
      )
      raise "header split failed" unless header.include?(":docnumber: 1")

      options = Metanorma::Input::Header.extract_metanorma_options(
        "= Example\n:document-class: iso\n",
      )
      raise "options parse failed" unless options[:type] == "iso"

      source = <<~ADOC
        = Example
        :docnumber: 123

        == Scope
        Text (C) and foo--bar ... done.
      ADOC
      document = Metanorma::Document::Builder::Source.parse(
        source, format: :asciidoc, resolve_includes: false,
      )
      node = Metanorma::Document::Builder::Attributes.from_document(document)
      root = Metanorma::Document::Builder.build(document, node: node)
      raise "missing title" unless root.bibdata.title.first.content == "Example"
      raise "missing ellipsis" unless root.to_xml.include?("\u2026")
      features = $LOADED_FEATURES.grep(/asciidoctor/)
      puts "ASCIIDOCTOR_FEATURES=#{features.size} #{features.first(3).inspect}"
    RUBY
    env = { "BUNDLE_GEMFILE" => File.join(project_root, "Gemfile") }
    out, status = Open3.capture2e(
      env, RbConfig.ruby, "-rbundler/setup", "-I", lib_dir, "-e", script,
      chdir: project_root,
    )

    expect(status.success?).to be(true), out
    expect(out).to include("ASCIIDOCTOR_FEATURES=0 []")
  end
end
