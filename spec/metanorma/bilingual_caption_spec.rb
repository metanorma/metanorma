require "spec_helper"

# Keep the feature-specific filename required for this regression spec.
RSpec.describe Metanorma::Standoc do # rubocop:disable RSpec/SpecFilePathFormat
  let(:input) do
    <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      .lang:zh[示意图] lang:en[Schematic diagram]
      image::example.png[]

      .lang:zh[示意图] lang:en[Schematic diagram]
      |===
      |A |B
      |===

      NOTE: lang:zh[示意图] lang:en[Schematic diagram]
    INPUT
  end
  let(:doc) { Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS)) }
  let(:captions) do
    doc.xpath("//xmlns:figure/xmlns:name | //xmlns:table/xmlns:name")
  end

  %w[figure/name table/name note/p].each do |path|
    it "splits #{path} into Chinese and English", :aggregate_failures do
      nodes = doc.xpath("//xmlns:#{path.gsub('/', '/xmlns:')}")
      expect(nodes.map { |node| node["language"] }).to eq(%w[zh en])
      expect(nodes.map(&:text)).to eq(["示意图", "Schematic diagram"])
    end
  end

  it "assigns distinct IDs to all figure and table names",
     :aggregate_failures do
    ids = captions.map { |node| node["id"] }
    expect(ids).to all(be_a(String).and(matching(/\S/)))
    expect(ids.uniq.size).to eq(4)
  end
end
