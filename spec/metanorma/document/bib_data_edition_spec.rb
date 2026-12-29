# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# The roots parse bibdata with three different models.
[Metanorma::Document::Root,
 Metanorma::Standoc::Document::Root,
 Metanorma::Generic::Document::Root].each do |root|
  RSpec.describe root do
    def bibdata(editions)
      described_class.from_xml(<<~XML).bibdata
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata type="standard">#{editions}</bibdata>
        </metanorma>
      XML
    end

    it "reads the unlocalised edition after a localised copy" do
      localised = '<edition language="en">second edition</edition>'
      ["<edition>2</edition>", '<edition language="">2</edition>']
        .each do |plain|
          read = bibdata(localised + plain)
          expect([read.edition.content, read.edition.language.to_s])
            .to eq(["2", ""])
          expect(read.to_xml.scan(%r{<edition[^>]*>([^<]*)</edition>}).flatten)
            .to eq(["second edition", "2"])
        end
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
