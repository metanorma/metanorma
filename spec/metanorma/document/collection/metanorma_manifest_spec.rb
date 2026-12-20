# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

# rubocop:disable RSpec/ExampleLength

RSpec.describe "Metanorma site manifest source adapter" do
  let(:collection) { Metanorma::Document::Collection }

  def write(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  def adapter(root, options = {})
    collection::ManifestAdapter.new(
      root: root,
      options: { "manifest" => "metanorma.yml" }.merge(options),
    )
  end

  it "materializes documents, part relation and citation aliases" do
    Dir.mktmpdir("metanorma-manifest") do |dir|
      write(File.join(dir, "metanorma.yml"), <<~YAML)
        metanorma:
          source:
            files:
              - sources/doc-a/document.adoc
          collection:
            name: PDFa Documents
            organization: PDF Association
      YAML
      write(File.join(dir, "sources/doc-a/document.adoc"), <<~ADOC)
        = Document A
        :docnumber: 001
        :doctype: application-note
        :edition: 1
        :revdate: 2025-01-01
        :status: published
        :title-intro-en: Note 001
        :title-main-en: Document A
      ADOC

      result = adapter(dir, "role" => "members",
                            "aliases" => ["ISO 32000-2"]).materialize
      expect(result).to be_valid
      graph = result.graph
      expect(graph.nodes.map { |node| [node.id, node.kind] }).to eq(
        [["part-pdfa-documents", "part"],
         ["document-doc-a", "document"]],
      )
      part = graph.resolve("part-pdfa-documents")
      doc = graph.resolve("document-doc-a")
      expect(part.title).to eq("PDFa Documents")
      expect(doc.title).to eq("Note 001: Document A")
      expect(doc.metadata["docnumber"]).to eq("001")
      expect(doc.metadata["doctype"]).to eq("application-note")
      expect(doc.metadata["role"]).to eq("members")
      expect(doc.identity.aliases).to eq(["ISO 32000-2"])
      expect(doc.payload.ref).to eq("sources/doc-a/document.adoc")
      expect(doc.source_bindings.first.path)
        .to eq("sources/doc-a/document.adoc")
      relation = graph.relations.first
      expect([relation.from, relation.to, relation.role])
        .to eq(["part-pdfa-documents", "document-doc-a", "members"])
    end
  end

  it "adds anchored spine section nodes with fragment payloads" do
    Dir.mktmpdir("metanorma-spine") do |dir|
      write(File.join(dir, "metanorma-pdfa.yml"), <<~YAML)
        metanorma:
          source:
            files:
              - sources/reference/reference.adoc
          collection:
            name: PDF Reference
            organization: PDF Association
      YAML
      write(File.join(dir, "sources/reference/reference.adoc"), <<~ADOC)
        = Reference
        :mn-document-class: pdfa
        :title-main-en: Reference

        include::sections/01-scope.adoc[]
      ADOC
      write(File.join(dir, "sources/reference/sections/01-scope.adoc"),
            <<~ADOC)
              [[sec_Scope]]
              == Scope

              Body.
            ADOC

      result = adapter(dir, "manifest" => "metanorma-pdfa.yml",
                            "role" => "spine").materialize
      expect(result).to be_valid
      graph = result.graph
      section = graph.resolve("section-sections-01-scope")
      expect(section.kind).to eq("section")
      expect(section.title).to eq("Scope")
      expect(section.payload.ref)
        .to eq("sources/reference/reference.adoc#sec_Scope")
      expect(section.source_bindings.first.path)
        .to eq("sources/reference/sections/01-scope.adoc")
      expect(graph.relations.last.to).to eq(section.id)
    end
  end

  it "reports a missing source file" do
    Dir.mktmpdir("metanorma-missing") do |dir|
      write(File.join(dir, "metanorma.yml"), <<~YAML)
        metanorma:
          source:
            files:
              - sources/missing/document.adoc
          collection:
            name: Demo
      YAML
      result = adapter(dir).materialize
      expect(result).not_to be_valid
      expect(result.error_codes).to include("missing_source_file")
    end
  end
end
# rubocop:enable RSpec/ExampleLength
