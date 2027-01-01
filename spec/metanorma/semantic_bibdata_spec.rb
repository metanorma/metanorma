# frozen_string_literal: true

require_relative "../spec_helper"
require "tmpdir"

RSpec.describe Metanorma::SemanticBibdata do
  let(:semantic_xml) do
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
        <bibdata type="standard">
          <docidentifier>ISO 123</docidentifier>
          <docnumber>123</docnumber>
          <language>en</language>
        </bibdata>
        <sections><clause id="_c1"><p>Body</p></clause></sections>
      </metanorma>
    XML
  end
  let(:document) { Moxml.parse(semantic_xml) }

  it "extracts the bibdata element from the semantic document" do
    bibdata = described_class.from_document(document)
    expect(bibdata.to_xml).to include("<docidentifier>ISO 123</docidentifier>")
  end

  it "re-roots the bibdata into a document of its own" do
    bibdata = described_class.from_document(document)
    expect(bibdata.document.root).to eq(bibdata)
  end

  it "answers the node the full-document parse path yields" do
    reparsed = Moxml.parse(semantic_xml)
    full = described_class.reroot(described_class.at(reparsed))
    expect(described_class.from_document(document).to_xml).to eq(full.to_xml)
  end

  it "returns nil when the document has no bibdata" do
    expect(described_class.from_document(Moxml.parse("<metanorma/>")))
      .to be_nil
  end

  it "passes nil through reroot" do
    expect(described_class.reroot(nil)).to be_nil
  end

  describe "converter hand-off" do
    around do |example|
      Dir.mktmpdir { |dir| Dir.chdir(dir) { example.run } }
    end

    let(:source) do
      <<~ADOC
        = Test Document
        :mn-document-class: generic
        :docnumber: 1
        :no-isobib:

        == Clause

        Body.
      ADOC
    end

    it "fills the compile's sink with the re-rooted bibdata" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      sink = {}
      xml = Metanorma::Input::Asciidoc.new.process(
        source, "test.adoc", :generic,
        log: Metanorma::Utils::Log.new, novalid: true,
        Metanorma::SemanticBibdata::SINK_OPTION => sink
      )
      bibdata = sink[Metanorma::SemanticBibdata::SINK_KEY]
      expect(xml).to include("<metanorma")
      expect(bibdata).to be_a(Moxml::Node)
      expect(bibdata.to_xml).to include("<bibdata")
      expect(bibdata.document.root).to eq(bibdata)
    end
  end

  describe "compile hand-off" do
    it "reuses the captured bibdata instead of parsing the semantic XML" do # rubocop:disable RSpec/ExampleLength
      semantic_xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata type="standard"><docidentifier>ISO 123</docidentifier></bibdata>
        </metanorma>
      XML
      captured = described_class.from_document(
        Moxml.parse(semantic_xml),
      )
      compile = Metanorma::Compile.new

      expect(compile.semantic_bibdata("<<< not XML", captured))
        .to be(captured)
    end
  end
end
