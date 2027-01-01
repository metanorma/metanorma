# frozen_string_literal: true

require_relative "../../../spec_helper"
require "fileutils"
require "tmpdir"
require "ceradoc"

RSpec.describe "Metanorma::Document::Builder::Source document context" do
  let(:source_class) { Metanorma::Document::Builder::Source }

  def text_content(document)
    collected = []
    walk = lambda do |node|
      case node
      when Array then node.each { |child| walk.call(child) }
      when Ceradoc::CoreModel::TextContent then collected << node.text.to_s
      else
        if node.is_a?(Lutaml::Model::Serializable)
          node.class.attributes.each_key do |name|
            value = node.public_send(name)
            walk.call(value) if value.is_a?(Array) ||
              value.is_a?(Lutaml::Model::Serializable)
          end
        end
      end
    end
    walk.call(Array(document.children))
    collected.join("\n")
  end

  it "exposes the document context and runs the before_parse hook on the document and its includes" do
    seen = []
    hook_id = Ceradoc::Hooks.register(:before_parse, name: "spec-source-context") do |text, format:, **|
      context = source_class.document_context
      seen << {
        format: format,
        base_dir: context&.base_dir,
        docfile: context&.docfile,
        included: text.include?("PART_BODY"),
      }
      marker = text.include?("PART_BODY") ? "HOOKED INCLUDED" : "HOOKED MAIN"
      "#{text}\n#{marker}\n"
    end

    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "part.adoc"), "== Included\n\nPART_BODY\n")
      docfile = File.join(dir, "main.adoc")
      source = "= Title\n\n== Main\n\ninclude::part.adoc[]\n"
      core = source_class.parse(source, base_dir: dir,
                                           resolve_includes: true,
                                           docfile: docfile)

      expect(seen.map { |entry| entry[:format] }).to all(eq(:asciidoc))
      expect(seen.map { |entry| entry[:base_dir] }).to all(eq(File.expand_path(dir)))
      expect(seen.map { |entry| entry[:docfile] }).to all(eq(docfile))
      expect(seen.any? { |entry| entry[:included] }).to be(true)
      text = text_content(core)
      expect(text).to include("HOOKED MAIN")
      expect(text).to include("HOOKED INCLUDED")
    end
  ensure
    Ceradoc::Hooks.remove(:before_parse, hook_id) if hook_id
  end

  it "drops empty nested structured-text open blocks emitted by a before_parse hook" do
    hook_id = Ceradoc::Hooks.register(:before_parse, name: "spec-nested-yaml2text") do |text, format:, **|
      next text unless text.include?("CATALOG_PLACEHOLDER")

      text.sub("CATALOG_PLACEHOLDER", <<~ADOC.chomp)
        [yaml2text,profiles.yaml,LOW_data]
        --

        --

        === Family

        ==== AC-1 ACCESS CONTROL

        Control text.
      ADOC
    end

    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "catalog.adoc"),
                 "== Catalog\n\nCATALOG_PLACEHOLDER\n")
      docfile = File.join(dir, "main.adoc")
      source = "= Title\n\ninclude::catalog.adoc[]\n"
      core = source_class.parse(source, base_dir: dir,
                                          resolve_includes: true,
                                          docfile: docfile)

      text = text_content(core)
      expect(text).to include("Family")
      expect(text).to include("AC-1 ACCESS CONTROL")
      expect(text).to include("Control text.")
      expect(text).not_to include("yaml2text")
    end
  ensure
    Ceradoc::Hooks.remove(:before_parse, hook_id) if hook_id
  end

  it "advances the current source directory to each included file" do
    seen = []
    hook_id = Ceradoc::Hooks.register(:before_parse, name: "spec-current-dir") do |text, format:, **|
      context = source_class.document_context
      seen << [text.include?("MAIN_BODY") ? :main :
               (text.include?("PART_BODY") ? :part : :leaf),
               context&.current_dir]
      text
    end

    Dir.mktmpdir do |dir|
      sections = File.join(dir, "sections")
      FileUtils.mkdir_p(sections)
      File.write(File.join(sections, "part.adoc"),
                 "== Part\n\nPART_BODY\n\ninclude::leaf.adoc[]\n")
      File.write(File.join(sections, "leaf.adoc"), "LEAF_BODY\n")
      docfile = File.join(dir, "main.adoc")
      source = "= Title\n\n== Main\n\nMAIN_BODY\n\n" \
               "include::sections/part.adoc[]\n"
      source_class.parse(source, base_dir: dir,
                                 resolve_includes: true,
                                 docfile: docfile)

      by_file = seen.to_h
      expect(by_file[:main]).to eq(File.expand_path(dir))
      expect(by_file[:part]).to eq(File.expand_path(sections))
      expect(by_file[:leaf]).to eq(File.expand_path(sections))
    end
  ensure
    Ceradoc::Hooks.remove(:before_parse, hook_id) if hook_id
  end
end
