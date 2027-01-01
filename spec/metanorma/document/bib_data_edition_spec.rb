# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# The roots parse bibdata with three different models.
[Metanorma::Document::Root,
 Metanorma::Standoc::Document::Root,
 Metanorma::Generic::Document::Root].each do |root|
  RSpec.describe root do
    let(:localised) { '<edition language="en">second edition</edition>' }
    let(:plain) { "<edition>2</edition>" }
    let(:copies) { bibdata(localised + plain) }
    let(:model) { bibdata("").class }
    let(:edition) { Metanorma::Document::Relaton::Edition.new(content: "3") }

    def document(editions)
      described_class.from_xml(<<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata type="standard">#{editions}</bibdata>
        </metanorma>
      XML
    end

    def bibdata(editions)
      document(editions).bibdata
    end

    def written(model)
      model.to_xml.scan(%r{<edition[^>]*>([^<]*)</edition>}).flatten
    end

    context "when a flavour repeats the singular mapping, as IETF does" do
      def flavour_bibdata(editions)
        flavour = Class.new(model) do
          xml do
            element "bibdata"
            map_element "edition", to: :edition
          end
        end
        flavour.from_xml("<bibdata>#{editions}</bibdata>")
      end

      it "writes a single edition only once" do
        expect(written(flavour_bibdata(plain))).to eq(["2"])
      end

      it "writes each copy once in input order", :aggregate_failures do
        xml = %(#{localised}<edition language="">2</edition>)
        read = flavour_bibdata(xml)
        expect(read.edition.content).to eq("2")
        expect(written(read)).to eq(["second edition", "2"])
      end
    end

    it "reads the unlocalised edition after a copy", :aggregate_failures do
      expect([copies.edition.content, copies.edition.language.to_s])
        .to eq(["2", ""])
      expect(written(copies)).to eq(["second edition", "2"])
    end

    it "treats an empty language as unlocalised", :aggregate_failures do
      read = bibdata(%(#{localised}<edition language="">2</edition>))
      expect([read.edition.content, read.edition.language.to_s])
        .to eq(["2", ""])
      expect(written(read)).to eq(["second edition", "2"])
    end

    it "writes every edition back as part of its document" do
      expect(written(document(localised + plain)))
        .to eq(["second edition", "2"])
    end

    it "round-trips a single numbered edition through the document" do
      doc = document('<edition number="2">Second</edition>')
      saved = described_class.from_xml(doc.to_xml).bibdata.edition
      expect([saved.number, saved.content]).to eq(["2", "Second"])
    end

    it "keeps an unlocalised edition that comes first", :aggregate_failures do
      read = bibdata(plain + localised)
      expect([read.edition.content, read.edition.language.to_s])
        .to eq(["2", ""])
      expect(written(read)).to eq(["2", "second edition"])
    end

    it "writes an edition set in code in place of the copies read" do
      copies.edition = edition
      expect(written(copies)).to eq(["3"])
    end

    it "clears the copies when the replacement is cleared" do
      copies.edition = edition
      copies.edition = nil
      expect(written(copies)).to eq([])
    end

    it "clears the selected edition when all copies are removed" do
      copies.edition_variants = []
      expect([copies.edition, written(copies)]).to eq([nil, []])
    end

    it "writes later changes to an edition equal to the one it replaced" do
      read = bibdata("<edition>2</edition>")
      read.edition = Metanorma::Document::Relaton::Edition.new(content: "2")
      read.edition.content = "3"
      expect(written(read)).to eq(["3"])
    end

    it "writes an edition however bibdata was given it" do
      given = [model.new(edition: edition), model.new("edition" => edition),
               model.new(edition: { content: "3" }),
               model.from_json('{"edition":{"content":"3"}}')]
      expect(given.map { |bib| written(bib) }).to all(eq(["3"]))
    end

    it "writes the selected edition to the singular JSON field" do
      expect(JSON.parse(copies.to_json).dig("edition", "content")).to eq("2")
    end

    it "keeps every edition through JSON", :aggregate_failures do
      again = model.from_json(copies.to_json)
      expect([again.edition.content, written(again)])
        .to eq(["2", ["second edition", "2"]])
      again.edition.content = "3"
      expect(written(again)).to eq(["second edition", "3"])
    end

    it "skips an unlocalised number-only copy", :aggregate_failures do
      read = bibdata('<edition numberonly="true">second</edition>' \
                     "<edition>2</edition>")
      expect(read.edition.content).to eq("2")
      expect(read.to_xml).to include('numberonly="true"')
    end

    it "keeps the language when every edition is localised" do
      read = bibdata('<edition language="fr">deuxième édition</edition>' \
                     '<edition language="en">second edition</edition>').edition
      expect([read.content, read.language]).to eq(["deuxième édition", "fr"])
    end
  end
end
