require "spec_helper"
require_relative "table_heavy_doc"

# The task card keeps this fixture and its specs together under support/bench.
RSpec.describe Metanorma::Bench::TableHeavyDoc do # rubocop:disable RSpec/SpecFilePathFormat
  context "with requested sizes" do
    let(:content) do
      described_class.new(subsections: 3, rows: 8).write("tables.adoc")
      File.read("tables.adoc")
    end

    it "writes one large clause" do
      expect(content.scan(/^== /).size).to eq 1
    end

    it "writes the requested subsections" do
      expect(content.scan(/^=== /).size).to eq 3
    end

    it "writes the requested total table rows" do
      expect(content.scan(/^\|Value /).size).to eq 8
    end

    it "distributes rows evenly across subsections" do
      counts = content.split(/^=== /).drop(1)
        .map { |section| section.scan(/^\|Value /).size }
      expect(counts).to eq [3, 3, 2]
    end
  end

  context "with defaults" do
    let(:content) { described_class.new.to_adoc }

    it "has 450 subsections" do
      expect(content.scan(/^=== /).size).to eq 450
    end

    it "has 362 total rows" do
      expect(content.scan(/^\|Value /).size).to eq 362
    end

    it "has no stem" do
      expect(content).not_to include("stem")
    end
  end

  it "supports subsections without tables" do
    content = described_class.new(subsections: 2, rows: 0).to_adoc
    expect(content).not_to include("|===")
  end

  it "rejects invalid sizes" do
    [{ subsections: 0 }, { subsections: -1 }, { rows: -1 }, { rows: 1.5 }]
      .each do |options|
        expect { described_class.new(**options) }.to raise_error(ArgumentError)
      end
  end
end
