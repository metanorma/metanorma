# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# The roots parse bibdata with three different models.
[Metanorma::Document::Root,
 Metanorma::Standoc::Document::Root,
 Metanorma::Generic::Document::Root].each do |root|
  RSpec.describe root do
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

    it "reads the unlocalised edition after a localised copy" do
      localised = '<edition language="en">second edition</edition>'
      ["<edition>2</edition>", '<edition language="">2</edition>']
        .each do |plain|
          read = bibdata(localised + plain)
          expect([read.edition.content, read.edition.language.to_s])
            .to eq(["2", ""])
          expect(written(read)).to eq(["second edition", "2"])
        end
    end

    it "writes every edition back as part of its document" do
      editions = '<edition language="en">second edition</edition>' \
                 "<edition>2</edition>"
      expect(written(document(editions))).to eq(["second edition", "2"])
    end

    it "writes an edition set in code in place of the copies read" do
      read = bibdata('<edition language="en">second edition</edition>' \
                     "<edition>2</edition>")
      read.edition = Metanorma::Document::Relaton::Edition.new(content: "3")
      expect(written(read)).to eq(["3"])
      read.edition = nil
      expect(written(read)).to eq([])
    end

    it "writes later changes to an edition equal to the one it replaced" do
      read = bibdata("<edition>2</edition>")
      read.edition = Metanorma::Document::Relaton::Edition.new(content: "2")
      read.edition.content = "3"
      expect(written(read)).to eq(["3"])
    end

    it "writes an edition however bibdata was given it" do
      model = bibdata("").class
      edition = Metanorma::Document::Relaton::Edition.new(content: "3")
      given = [model.new(edition: edition), model.new("edition" => edition),
               model.new(edition: { content: "3" }),
               model.from_json('{"edition":{"content":"3"}}')]
      expect(given.map { |bib| written(bib) }).to all(eq(["3"]))
    end

    it "keeps every edition through JSON" do
      read = bibdata('<edition language="en">second edition</edition>' \
                     "<edition>2</edition>")
      again = read.class.from_json(read.to_json)
      expect([again.edition.content, written(again)])
        .to eq(["2", ["second edition", "2"]])
      again.edition.content = "3"
      expect(written(again)).to eq(["second edition", "3"])
    end

    it "skips an unlocalised number-only copy" do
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
