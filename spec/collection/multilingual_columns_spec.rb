# frozen_string_literal: true

require_relative "../spec_helper"
require "metanorma/collection/multilingual/multilingual"

# Each paragraph of a bilingual collection is put beside its translation,
# with the blocks up to the next paragraph, and with no other block. Two
# expressions went wrong on Leptris: a template pattern starting with "//"
# searches the document again for every node, and generate-id() without an
# argument takes the wrong node in a predicate, which repeated the blocks.
RSpec.describe Metanorma::Collection::Multilingual do
  def container(language, paragraphs)
    body = (1..paragraphs).map do |i|
      "<p id='#{language}#{i}'>#{language} #{i}</p><formula>(#{i})</formula>"
    end
    <<~XML
      <doc-container>
        <metanorma xmlns="https://www.metanorma.org/ns/bipm">
          <sections>#{body.join}</sections>
        </metanorma>
      </doc-container>
    XML
  end

  def columns(paragraphs)
    input = "<metanorma-collection xmlns='http://metanorma.org'>" \
            "#{container('en', paragraphs)}#{container('fr', paragraphs)}" \
            "</metanorma-collection>"
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    xml = described_class.new({ converter_options: {} }).to_bilingual(input)
    seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    [Nokogiri::XML(xml), seconds]
  end

  it "puts every paragraph beside its translation once, in seconds" do
    xml, seconds = columns(40)
    rows = xml.xpath("//*[local-name() = 'cross-align']").map do |row|
      row.xpath("./*[local-name() = 'align-cell']").map { |c| c.text.strip }
    end

    aggregate_failures do
      expect(rows)
        .to eq((1..40).map { |i| ["en #{i}(#{i})", "fr #{i}(#{i})"] })
      expect(seconds).to be < 10
    end
  end
end
