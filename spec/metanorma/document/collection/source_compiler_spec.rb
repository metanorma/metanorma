require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe Metanorma::Document::Collection::SourceCompiler do
  let(:dir) { Dir.mktmpdir("source-compiler") }
  let(:collection) { Metanorma::Document::Collection }

  after { FileUtils.rm_rf(dir) }

  def document_node(id, body)
    File.write(File.join(dir, "#{id}.adoc"),
               "= #{id}\nA\n:docnumber: 1\n:no-isobib:\n" \
               ":mn-document-class: generic\n\n[[X]]\n== Clause 1\n\n#{body}\n")
    collection::InformationNode.new(
      id: id, kind: "document",
      source_bindings: [collection::SourceBinding.new(root: dir,
                                                      path: "#{id}.adoc")]
    )
  end

  # bad.adoc has a broken xref (policy error): the build gate stops its
  # compile with SystemExit (metanorma#1822).
  context "when the build gate stops one document" do
    let(:result) do
      described_class.new(
        graph: nil, compile_dir: File.join(dir, "out"), cache: false,
        nodes: [document_node("bad", "See <<UNDEFINED_REF>>."),
                document_node("good", "Fine.")]
      ).compile
    end

    it "still compiles the other documents" do
      expect(result.compiled.map { |c| c["node"] }).to eq ["good"]
    end

    it "reports the gated document as a compile error" do
      expect(result.errors.map { |d| [d.code, d.subject] })
        .to eq [%w(compile_error bad)]
    end
  end

  context "with a shared presentation model cache" do
    let(:cache) { Metanorma::Core::PresentationModelCache.new }
    let(:out) { File.join(dir, "out") }
    let(:body) { "Cached body." }

    def compile_cached(force: false)
      described_class.new(
        graph: nil, compile_dir: out, force: force,
        nodes: [document_node("cached", body)], model_cache: cache
      ).compile
    end

    it "parses presentation XML once across compiles and reparses on change" do
      first = compile_cached
      expect(first.errors).to be_empty
      expect(cache.stats).to eq(entries: 1, hits: 0, misses: 1)
      model = first.payloads.values.first

      second = compile_cached
      expect(second.errors).to be_empty
      expect(second.payloads.values.first).to equal(model)
      expect(cache.stats).to eq(entries: 1, hits: 1, misses: 1)

      body.replace("Changed body.")
      third = compile_cached(force: true)
      expect(third.errors).to be_empty
      changed = third.payloads.values.first
      expect(changed).not_to equal(model)
      expect(changed.to_xml).to include("Changed body.")
      expect(cache.stats).to eq(entries: 2, hits: 1, misses: 2)
    end
  end
end
