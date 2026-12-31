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

      attr_reader :log

      def initialize(xml = nil)
        return unless xml

        @conv = Metanorma::Standoc::Converter.new(:standoc, {})
        @log = Metanorma::Utils::Log.new
        @log.add_msg(Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES)
        @xml = xml
      end

      def schema_file
        "a.rng"
      end

      def to_xml(_doc)
        @xml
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
    reset_validate_caches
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

  describe "schema caching" do
    let(:schema_path) { File.join(schema_dir, "a.rng") }

    it "compiles the schema once for repeated validations" do
      allow(Leptris::XML::RelaxNG).to receive(:parse_file).and_call_original
      results = [validate_xml(schema_path, doc_xml),
                 validate_xml(schema_path, doc_xml)]
      expect(results).to eq([[], []])
      expect(Leptris::XML::RelaxNG).to have_received(:parse_file).once
    end

    it "reports the same errors from the cached schema" do
      first = validate_xml(schema_path, bad_doc_xml)
      second = validate_xml(schema_path, bad_doc_xml)
      expect(first).not_to be_empty
      expect(second).to eq first
    end

    it "recompiles when an included schema file changes" do
      expect(validate_xml(schema_path, doc_xml)).to be_empty
      rewrite_included_schema
      errors = validate_xml(schema_path, doc_xml)
      expect(errors.map { |e| e[:message] }).to include(/req/)
    end

    it "recompiles when an included schema file's mtime changes" do
      allow(Leptris::XML::RelaxNG).to receive(:parse_file).and_call_original
      validate_xml(schema_path, doc_xml)
      touch_included_schema
      validate_xml(schema_path, doc_xml)
      expect(Leptris::XML::RelaxNG).to have_received(:parse_file).twice
    end

    it "validates a serialized string with the same findings as a file" do
      file_errors = validate_xml(schema_path, bad_doc_xml)
      expect(string_errors(schema_path, bad_doc_xml)).to eq file_errors
    end

    it "validates a serialized document without a temporary file" do
      doc_validator = validator_class.new(doc_xml)
      allow(Tempfile).to receive(:open).and_call_original
      expect { doc_validator.schema_validate(nil, schema_path) }
        .to output(/Syntax Valid!/).to_stderr
      expect(Tempfile).not_to have_received(:open)
    end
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

    def spy_fragment_compilation
      allow(fragment_validator).to receive(:schema_grammars).and_call_original
      allow(fragment_validator).to receive(:stage_schema_closure)
        .and_call_original
    end

    def thing_fragment_result
      fragment_validator.validate_document_fragment("<thing></thing>").first
    end

    it "reuses fragment grammars and define tables across fragments" do
      spy_fragment_compilation
      results = [thing_fragment_result, thing_fragment_result]
      expect(results).to eq [true, true]
      expect(fragment_validator).to have_received(:schema_grammars).once
      expect(fragment_validator).to have_received(:stage_schema_closure).once
    end
  end

  describe "DOM duplication" do
    it "returns the document itself when nothing needs stripping" do
      doc = plain_doc
      expect(validator.formattedstr_strip_for_validation(doc)).to equal(doc)
    end

    it "duplicates and strips when an extension needs stripping" do
      doc = extension_doc
      stripped = validator.formattedstr_strip_for_validation(doc)
      expect(stripped).not_to equal(doc)
      expect(doc.xpath("//*[@bar]")).not_to be_empty
      expect(stripped.xpath("//*[@bar]")).to be_empty
    end
  end

  after do
    FileUtils.remove_entry(schema_dir)
  end

  def plain_doc
    Nokogiri::XML(<<~XML)
      <metanorma>
        <sections><clause id="a"><p id="b">x</p></clause></sections>
      </metanorma>
    XML
  end

  def extension_doc
    Nokogiri::XML(<<~XML)
      <metanorma>
        <metanorma-extension><child bar="1"/></metanorma-extension>
      </metanorma>
    XML
  end

  def reset_validate_caches
    %i(metanorma_validation_rng_cache
       metanorma_validation_schema_signatures
       metanorma_validation_schema_defines
       metanorma_validation_fragment_schemas).each do |key|
      Metanorma::Context.current.reset!(key)
    end
  end

  def validate_xml(schema, xml)
    validator.schema_validate_errors(schema, write_doc(xml))
  end

  def string_errors(schema, xml)
    validator.schema_validate_xml_errors(schema, xml)
  end

  def rewrite_included_schema
    included = File.join(schema_dir, "b.rng")
    File.write(included,
               File.read(included).sub("<empty/>", '<attribute name="req"/>'))
  end

  def touch_included_schema
    included = File.join(schema_dir, "b.rng")
    touched = Time.now + 60
    File.utime(touched, touched, included)
  end

  def write_doc(xml)
    path = File.join(schema_dir, "doc.xml")
    File.write(path, xml)
    path
  end
end
