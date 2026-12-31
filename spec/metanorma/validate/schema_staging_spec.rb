# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"

RSpec.describe Metanorma::Standoc::Validate do
  # The packed toolchain's memfs cannot be reproduced locally, but the
  # mechanism it exercises is exact: compiling a schema that uses
  # <include href> from a bare string fails with "no base URI", and the
  # staged closure must reproduce the include geometry so the compile
  # matches parse_file's output (metanorma-standoc#1416).
  let(:validator_class) do
    Class.new do
      include Metanorma::Standoc::Validate::Schema

      def schema_file
        "a.rng"
      end
    end
  end

  subject(:validator) { validator_class.new }

  let(:schema_dir) { Dir.mktmpdir }

  let(:doc_xml) do
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <thing/>
    XML
  end

  let(:bad_doc_xml) do
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <wrong/>
    XML
  end

  before do
    File.write(File.join(schema_dir, "a.rng"), <<~RNG)
      <?xml version="1.0" encoding="UTF-8"?>
      <grammar xmlns="http://relaxng.org/ns/structure/1.0"
               datatypeLibrary="http://www.w3.org/2001/XMLSchema-datatypes">
        <include href="b.rng"/>
      </grammar>
    RNG
    File.write(File.join(schema_dir, "b.rng"), <<~RNG)
      <?xml version="1.0" encoding="UTF-8"?>
      <grammar xmlns="http://relaxng.org/ns/structure/1.0"
               datatypeLibrary="http://www.w3.org/2001/XMLSchema-datatypes">
        <define name="thing">
          <element name="thing"><empty/></element>
        </define>
        <start>
          <ref name="thing"/>
        </start>
      </grammar>
    RNG
  end

  it "bare string compilation of an including schema has no base URI" do
    expect do
      Leptris::XML::RelaxNG.parse(
        File.read(File.join(schema_dir, "a.rng")),
      )
    end.to raise_error(Leptris::XML::Error, /no base URI/)
  end

  it "compiles the including schema through the staged closure" do
    doc = Leptris::XML.parse(doc_xml, readonly: true)
    errors = validator.schema_validate_errors(
      File.join(schema_dir, "a.rng"), write_doc(doc_xml)
    )
    expect(errors).to be_empty
  end

  it "reports the errors the file-compiled schema reports" do
    errors = validator.schema_validate_errors(
      File.join(schema_dir, "a.rng"), write_doc(bad_doc_xml)
    )
    expect(errors).not_to be_empty
    expect(errors.first[:message]).to include("wrong")
  end

  it "stages an include from a neighbouring folder inside the given folder" do
    shared = File.join(schema_dir, "shared")
    own = File.join(schema_dir, "own", "own.rng")
    FileUtils.mkdir_p([shared, File.dirname(own)])
    FileUtils.mv(File.join(schema_dir, "b.rng"), shared)
    File.write(own, File.read(File.join(schema_dir, "a.rng"))
      .sub("b.rng", "../shared/b.rng"))
    Dir.mktmpdir do |outer|
      staged = validator.stage_schema_closure(own, File.join(outer, "stage"))
      expect(Dir.children(outer)).to eq(["stage"])
      expect(File.file?(File.expand_path("../shared/b.rng", File.dirname(staged))))
        .to be(true)
    end
    expect(validator.schema_validate_errors(own, write_doc(doc_xml))).to be_empty
  end

  def write_interleaved_schema
    schema = File.join(schema_dir, "interleaved.rng")
    File.write(schema, <<~RNG)
      <element name="thing" xmlns="http://relaxng.org/ns/structure/1.0">
        <interleave>
          <attribute name="token"/>
          <optional><attribute name="hint"/></optional>
        </interleave>
      </element>
    RNG
    schema
  end

  it "keeps an invalid verdict when the engine gives no findings" do
    errors = validator.schema_validate_errors(
      write_interleaved_schema, write_doc(doc_xml)
    )
    expect(errors.size).to eq(1)
    expect(errors.first[:message]).not_to be_empty
  end

  describe "passthrough fragments" do
    let(:fragment_validator) do
      conv = Metanorma::Standoc::Converter.new(:standoc, {})
      allow(conv).to receive(:xml_namespace).and_return("")
      described_class.new(conv).tap do |v|
        allow(v).to receive(:schema_location)
          .and_return(File.join(schema_dir, "a.rng"))
      end
    end

    def hide_schemas_from_native_io
      allow(Leptris::XML::RelaxNG).to receive(:parse_file)
        .and_wrap_original do |parse, path|
          FileUtils.rm_f(Dir[File.join(schema_dir, "*.rng")])
          parse.call(path)
        end
    end

    it "validates when native IO cannot see the original schemas" do
      hide_schemas_from_native_io
      valid, errors = fragment_validator
        .validate_document_fragment("<thing></thing>")
      expect(valid).to be(true), errors.to_s
      expect(Leptris::XML::RelaxNG).to have_received(:parse_file)
    end

    it "returns a fragment failure when the included grammar is missing" do
      File.delete(File.join(schema_dir, "b.rng"))
      expect(fragment_validator.validate_document_fragment("<thing></thing>"))
        .to eq([false, "Did not expect element thing"])
    end
  end

  after do
    FileUtils.remove_entry(schema_dir)
  end

  def write_doc(xml)
    path = File.join(schema_dir, "doc.xml")
    File.write(path, xml)
    path
  end
end
