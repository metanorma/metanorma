# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Cleanup do
  def build_cleanup
    conv = Metanorma::Standoc::Converter.new(:standoc, {})
    conv.init(
      Asciidoctor.load("= Title\n:docfile: test.adoc\n:novalid:\n\nHi\n",
                       backend: :standoc, header_footer: true),
    )
    described_class.new(conv)
  end

  describe "#element_name_cleanup" do
    it "renames underscore element names across Nokogiri and Moxml trees" do
      cleanup = build_cleanup
      xml = "<root><outer_tag><inner_tag>a_b</inner_tag><plain/></outer_tag></root>"

      noko_doc = Nokogiri::XML(xml)
      cleanup.element_name_cleanup(noko_doc)
      expect(noko_doc.at("//outer-tag/inner-tag")&.text).to eq("a_b")
      expect(noko_doc.at("//outer_tag")).to be_nil

      moxml_doc = Moxml.new(:leptris).parse(xml)
      cleanup.element_name_cleanup(moxml_doc)
      expect(moxml_doc.at("//outer-tag/inner-tag")&.text).to eq("a_b")
      expect(moxml_doc.at("//outer_tag")).to be_nil
    end
  end

  describe "#empty_element_cleanup" do
    it "removes empty text elements while keeping expression/name and non-empty elements" do
      cleanup = build_cleanup
      xml = "<root><title/><author>A</author><expression><name/></expression><other/></root>"

      [Nokogiri::XML(xml), Moxml.new(:leptris).parse(xml)].each do |doc|
        cleanup.empty_element_cleanup(doc)
        expect(doc.at("//title")).to be_nil
        expect(doc.at("//author")&.text).to eq("A")
        expect(doc.at("//expression/name")).not_to be_nil
        expect(doc.at("//other")).not_to be_nil
      end
    end
  end

  describe "#svgmap_cleanup" do
    it "leaves documents without svgmap untouched in place" do
      cleanup = build_cleanup
      doc = Nokogiri::XML("<metanorma><sections><clause><p>Hello</p></clause></sections></metanorma>")
      original_clause = doc.at("//clause")

      cleanup.svgmap_cleanup(doc)
      expect(doc.at("//clause")).to equal(original_clause)
    end
  end

  describe "#passthrough_metanorma_cleanup" do
    it "leaves documents without metanorma passthroughs untouched in place" do
      cleanup = build_cleanup
      doc = Nokogiri::XML("<metanorma><sections><clause><p>Hello</p></clause></sections></metanorma>")
      original_root = doc.root

      cleanup.passthrough_metanorma_cleanup(doc)
      expect(doc.root).to equal(original_root)
    end

    it "still decodes and injects metanorma passthrough markup when present" do
      cleanup = build_cleanup
      doc = Nokogiri::XML(
        '<metanorma><sections><p><passthrough formats="metanorma">&lt;em&gt;ok&lt;/em&gt;</passthrough></p></sections></metanorma>',
      )

      cleanup.passthrough_metanorma_cleanup(doc)
      expect(doc.at("//em")&.text).to eq("ok")
      expect(doc.at("//passthrough")).to be_nil
    end
  end

  describe "#metadata_shell_xml" do
    it "keeps metadata children and omits body sections" do
      cleanup = build_cleanup
      xml = <<~XML
        <metanorma type="semantic" version="1">
          <bibdata><title>Doc</title></bibdata>
          <metanorma-extension><presentation-metadata><k>v</k></presentation-metadata></metanorma-extension>
          <sections><clause><p>Huge body</p></clause></sections>
          <annex><p>Annex body</p></annex>
          <bibliography><references/></bibliography>
        </metanorma>
      XML

      [Nokogiri::XML(xml), Moxml.new(:leptris).parse(xml)].each do |doc|
        shell = Nokogiri::XML(cleanup.metadata_shell_xml(doc))
        expect(shell.root["type"]).to eq("semantic")
        expect(shell.at("//xmlns:bibdata/xmlns:title")&.text).to eq("Doc")
        expect(shell.at("//xmlns:metanorma-extension")).not_to be_nil
        expect(shell.at("//xmlns:sections")).to be_nil
        expect(shell.at("//xmlns:annex")).to be_nil
        expect(shell.at("//xmlns:bibliography")).to be_nil
      end
    end
  end
end
