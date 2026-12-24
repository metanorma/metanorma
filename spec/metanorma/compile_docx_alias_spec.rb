require "spec_helper"

# :doc is another name for :docx (metanorma/metanorma#1545). A flavor that
# offers :doc also accepts an explicit :docx in the compile pipeline, which
# goes through presentation XML and is named .docx, while a default compile
# still writes the DOCX once (through :doc).
RSpec.describe Metanorma::Compile do
  let(:processor) { Metanorma::Standoc::Processor.new }

  let(:compile) do
    described_class.allocate.tap do |c|
      c.instance_variable_set(:@processor, processor)
      c.instance_variable_set(:@errors, [])
    end
  end

  it "accepts :docx as an extension for a flavor that offers :doc" do
    ext = compile.send(:extract_extensions, extension_keys: [:docx])
    expect(ext).to eq [:docx]
  end

  it "reports no unsupported-format error for :docx" do
    compile.send(:extract_extensions, extension_keys: [:docx])
    expect(compile.instance_variable_get(:@errors)).to be_empty
  end

  it "schedules one DOCX write when both :doc and :docx are asked for" do
    ext = compile.send(:extract_extensions, extension_keys: %i[doc docx html])
    expect(ext).to eq %i[docx html]
  end

  it "passes the deduplicated list on to the compile run" do
    options = { extension_keys: %i[docx doc] }
    compile.send(:get_extensions, options)
    expect(options[:extension_keys]).to eq %i[docx presentation]
  end

  it "schedules one DOCX write for repeated :docx keys" do
    ext = compile.send(:extract_extensions, extension_keys: %i[docx docx])
    expect(ext).to eq %i[docx]
  end

  it "schedules one DOCX write for :doc with repeated :docx keys" do
    ext = compile.send(:extract_extensions,
                       extension_keys: %i[doc docx docx])
    expect(ext).to eq %i[docx]
  end

  it "reports the .docx file in output_format_mapping after a :docx run" do
    compile.instance_variable_set(:@extensions, %i[docx presentation])
    expect(compile.output_format_mapping)
      .to eq(docx: "docx", presentation: "presentation.xml")
  end

  it "resolves :docx to docx for a processor that lists :doc only" do
    expect(Metanorma::Processor.extension_for(processor, :docx))
      .to eq "docx"
  end

  it "resolves nothing for a format the processor does not offer" do
    expect(Metanorma::Processor.extension_for(processor, :sts)).to be_nil
  end

  it "keeps :doc and :docx apart when they write different files" do
    allow(processor).to receive(:output_formats)
      .and_return(doc: "doc", docx: "docx")
    ext = compile.send(:extract_extensions, extension_keys: %i[doc docx])
    expect(ext).to eq %i[doc docx]
  end

  it "gives :docx the .docx suffix" do
    expect(compile.send(:effective_output_formats, {})[:docx]).to eq "docx"
  end

  it "does not add :docx to the default extensions" do
    ext = compile.send(:extract_extensions, {})
    expect(ext).not_to include(:docx)
  end

  it "builds presentation XML for an explicit :docx" do
    expect(compile.send(:get_extensions, extension_keys: [:docx]))
      .to include(:presentation)
  end

  it "names the :docx output file .docx" do
    of = Metanorma::Compile::OutputFilename.new("doc1", "out", processor)
    expect(of.for_format(:docx)).to eq File.expand_path("out/doc1.docx")
  end

  it "routes :docx through presentation XML in the processor" do
    expect(processor.use_presentation_xml(:docx)).to be true
  end

  it "compiles a standoc document with an explicit :docx to a .docx file" do # rubocop:disable RSpec/ExampleLength
    Dir.mktmpdir do |dir|
      src = File.join(dir, "doc1.adoc")
      File.write(src, <<~ADOC)
        = Document title
        Author
        :docfile: doc1.adoc
        :novalid:
        :mn-document-class: standoc

        == Clause

        Body text.
      ADOC
      described_class.new.compile(src, type: "standoc",
                                       extension_keys: [:docx],
                                       agree_to_terms: true)
      expect(File.binread(File.join(dir, "doc1.docx"), 2)).to eq "PK"
    end
  end
end
