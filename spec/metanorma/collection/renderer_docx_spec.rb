# frozen_string_literal: true

require "spec_helper"
require "metanorma/docx"
require "zip"

RSpec.describe Metanorma::Collection::Renderer do
  let(:manifest) { "spec/fixtures/collection/docx/collection.yml" }
  let(:outdir) { File.expand_path("output") }
  let(:path) { File.join(outdir, "collection.docx") }

  def render(formats)
    collection = Metanorma::Collection.parse(manifest, novalid: true)
    collection.render(format: formats, output_folder: outdir,
                      compile: { install_fonts: false })
    Dir.glob("#{outdir}/**/*.docx")
  end

  def word_document
    xml = Zip::File.open(path) { |zip| zip.read("word/document.xml") }
    Nokogiri::XML(xml, &:strict)
  end

  # The front matter has its own (Roman-numbered) section. A next-page
  # break ending the decimal-numbered body separates consecutive members.
  def member_texts
    word_document.xpath("//w:body/w:p").slice_after do |paragraph|
      paragraph.at_xpath("./w:pPr/w:sectPr[w:type/@w:val='nextPage']" \
                         "[w:pgNumType/@w:fmt='decimal']")
    end.map { |paragraphs| paragraphs.map(&:text).join(" ") }
  end

  def expected_members
    [
      include("OIML R 129-1", "charges for postage, freight or storage"),
      include("OIML R 129-2", "examination and tests specified in Annex A"),
      include("OIML R 129-3", "results of the various tests and examinations"),
      include("OIML R 129-4", "results of the evaluation to which a type"),
    ]
  end

  def add_collection_content
    File.write(manifest, <<~YAML, mode: "a")
      prefatory-content: |
        == Foreword

        Welcome to *our* collection
      final-content: |
        == Exordium

        Hic explicit
    YAML
  end

  def expect_collection_order(first, last)
    markers = ["Welcome to our collection", first, last, "Hic explicit"]
    expect(member_texts.join(" ").scan(Regexp.union(markers))).to eq(markers)
  end

  it "separates all OIML R 129 parts in order for :doc", :aggregate_failures do
    expect(render([:doc])).to eq([path])
    expect(member_texts).to match(expected_members)
  end

  it "places the foreword and final clause around the members for :doc",
     :aggregate_failures do
    add_collection_content
    expect(render([:doc])).to eq([path])
    expect_collection_order("charges for postage, freight or storage",
                            "results of the evaluation to which a type")
  end

  it "accepts :docx alone" do
    expect(render([:docx])).to eq([path])
  end

  it "writes once for both Word aliases", :aggregate_failures do
    allow(Uniword::DocumentWriter).to receive(:new).and_call_original
    expect(render(%i[doc docx])).to eq([path])
    expect(Uniword::DocumentWriter).to have_received(:new).once
  end

  context "with bilingual alignment" do
    let(:manifest) { "spec/fixtures/collection/docx/bilingual.yml" }
    let(:english) { "Measure the length in metres." }
    let(:french) { "Mesurer la longueur en mètres." }

    def aligned_paragraphs
      xml = File.read(File.join(outdir, "collection.presentation.xml"))
      document = Nokogiri::XML(xml, &:strict).remove_namespaces!
      document.xpath("//doc-container[1]//align-cell/p").map(&:text)
    end

    def add_unheaded_blocks
      File.write(manifest, <<~YAML, mode: "a")
        prefatory-content: |
          * Opening item
        final-content: |
          Closing paragraph

          * Unordered item

          //-

          . Ordered item

          //-

          Glossary term:: Glossary definition

          WARNING: Closing warning

          [example]
          Closing example

          [quote]
          Closing quotation

          .Closing table
          |===
          |Closing cell
          |===

          .Closing figure
          image::spec/assets/correct.png[]
      YAML
    end

    def block_markers
      ["Opening item", english, french, "Closing paragraph",
       "Unordered item", "Ordered item", "Glossary term", "Glossary definition",
       "Closing warning", "Closing example", "Closing quotation",
       "Closing cell", "Closing figure"]
    end

    it "keeps unheaded collection blocks in order", :aggregate_failures do
      add_unheaded_blocks
      expect(render([:doc])).to eq([path])
      body = word_document.at_xpath("//w:body")
      expect(body.text.scan(Regexp.union(block_markers))).to eq(block_markers)
      expect(body.xpath(".//w:drawing").size).to eq(1)
    end

    it "keeps both bodies in separate Word sections", :aggregate_failures do
      expect(render(%i[doc docx])).to eq([path])
      expect(aligned_paragraphs).to eq([english, french])
      sentences = Regexp.union(english, french)
      expect(member_texts.map { |text| text.scan(sentences) })
        .to eq([[english], [french]])
    end

    it "includes the collection texts around both languages for :docx",
       :aggregate_failures do
      add_collection_content
      expect(render([:docx])).to eq([path])
      expect_collection_order(english, french)
    end
  end
end
