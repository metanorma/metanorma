# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe "Metanorma::Document::Direct model-native backend" do
  let(:source) do
    <<~SEL
      meta {
        mn-document-class: generic
        language: en
        docnumber: 17301
      }

      = Rice

      ~~ Scope
      type: iso-standard.section.scope

      This document specifies rice.

      ~~ Terms
      type: iso-standard.section.clause

      A second clause.
    SEL
  end

  def normalize_xml(xml)
    xml = xml.sub(/\A<\?xml[^>]*\?>\s*/, "")
    xml = xml.gsub(/\s+id="_[^"]*"/, "")
    xml = xml.sub(/<metanorma-extension>.*?<\/metanorma-extension>/m, "")
    xml.strip
  end

  describe Metanorma::Document::TransferModel do
    it "generates deterministic LML from the executable document model" do
      lml = described_class.lml
      expect(lml).to include('lml "1.0"')
      expect(lml).to include("models MetanormaTransfer version \"1.0.0\"")
      expect(lml).to include("class Document {", "class Bibdata {", "class Sections {",
                             "class Clause {", "class Paragraph {")
      expect(lml).to include('element "metanorma"')
      expect(lml).to include('map_element "clause" clause')
      expect(described_class.source_class("Clause"))
        .to eq(Metanorma::Standoc::Document::Sections::ContentSection)
      expect(described_class.source_class("Bibdata")).to eq(Relaton::Bib::Bibdata)
    end

    it "matches the checked-in generated transfer schema" do
      expect(File).to exist(described_class::DEFAULT_PATH)
      expect(File.read(described_class::DEFAULT_PATH)).to eq(described_class.lml)
      expect(described_class.check).to eq([])
    end
  end

  describe Metanorma::Document::Direct do
    before do
      skip "ceradoc native LML runtime unavailable" unless described_class.available?
    end

    it "fills the transfer model and materializes it through the model mappings" do
      result = described_class.materialize(source)
      expect(result.instance["type"]).to eq("semantic")
      expect(result.instance.dig("bibdata", "docnumber")).to eq("17301")
      expect(result.xml).to start_with(
        '<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic">'
      )
      expect(result.xml).to include(
        "<title>Scope</title><p>This document specifies rice.</p>"
      )
      expect(result.xml).to include("<title>Terms</title><p>A second clause.</p>")
    end

    it "matches the CoreModel/Builder semantic XML on the agreed fixture" do
      direct = described_class.to_xml(source)
      root = Metanorma::Document::Builder.parse(source, format: :selagraph)
      built = root.to_xml(declaration: true, encoding: "UTF-8",
                          escape_entities: true, indent: 0)
      expect(normalize_xml(direct)).to eq(normalize_xml(built))
    end
    it "derives content with Selagraph rules before materializing the model" do
      derived = <<~SEL
        mode: interpretive

        meta {
          mn-document-class: generic
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        Authored.

        rule add {
          text("Derived by rule.")
        }
      SEL
      result = described_class.materialize(derived)
      expect(result.diagnostics).to eq([])
      expect(result.xml).to include("<p>Authored.</p>")
      expect(result.xml).to include("<p>Derived by rule.</p>")
    end

  end
end
