# frozen_string_literal: true

require "spec_helper"
require "metanorma/document/site/graph"
require "metanorma/document/site/page_addresses"

RSpec.describe Metanorma::Document::Site::PageAddresses do
  let(:directory) { File.expand_path("../../../fixtures/site", __dir__) }
  let(:collection) do
    Metanorma::DocumentCollection::Root.from_xml(File.read(File.join(directory, "collection.xml")))
  end
  let(:documents) do
    collection.entry.entry.to_h do |entry|
      [entry.target, Metanorma::Standoc::Document::Root.from_xml(File.read(File.join(directory, entry.fileref)))]
    end
  end
  let(:graph) { Metanorma::Document::Site::Graph.new(collection, documents: documents) }

  # Hashing a node hashes its model's whole subtree, which made every page
  # of a large document cost as much as the document: addresses are keyed by
  # identity.
  it "keys addresses by node identity, so a lookup never hashes a model" do
    addresses = described_class.new(graph)
    expect(addresses.instance_variable_get(:@paths)).to be_compare_by_identity
    expect(graph.nodes.map { |node| addresses.file(node) }.uniq.size).to eq(graph.nodes.size)
  end
end
