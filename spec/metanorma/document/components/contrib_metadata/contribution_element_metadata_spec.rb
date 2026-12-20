# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Components::ContribMetadata::ContributionElementMetadata do
  let(:metadata_xml) do
    '<contrib-metadata date-time="2026-12-09T14:30:00+05:00">' \
      "<contributor><person><name>" \
      "<completename>Synthetic Editor</completename>" \
      "</name></person></contributor></contrib-metadata>"
  end

  it "preserves the contributor name and timestamp on an XML round trip" do
    metadata = described_class.from_xml(metadata_xml)

    [metadata, described_class.from_xml(metadata.to_xml)].each do |result|
      expect(result.date_time).to eq("2026-12-09T14:30:00+05:00")
      expect(result.contributor.person.name.completename.value)
        .to eq(["Synthetic Editor"])
    end
  end

  %w[add del].each do |tag|
    it "preserves #{tag} metadata and mixed content inside a paragraph" do
      paragraph_class = Metanorma::Document::Components::Paragraphs::ParagraphWithFootnote
      xml = "<p>Before <#{tag}>#{metadata_xml}changed <em>words</em></#{tag}> after</p>"
      paragraph = paragraph_class.from_xml(xml)

      [paragraph, paragraph_class.from_xml(paragraph.to_xml)].each do |result|
        mark = result.public_send(tag).first
        metadata = mark.contrib_metadata.first

        expect(result.text).to eq(["Before ", " after"])
        expect(mark.text).to eq(["changed "])
        expect(mark.em.first.text).to eq(["words"])
        expect(metadata.date_time).to eq("2026-12-09T14:30:00+05:00")
        expect(metadata.contributor.person.name.completename.value)
          .to eq(["Synthetic Editor"])
      end
    end
  end
end
