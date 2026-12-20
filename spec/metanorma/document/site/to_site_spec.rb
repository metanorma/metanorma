# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

RSpec.describe Metanorma::Document::CLI, ".to_site" do
  it "needs an input and an output directory" do
    expect { described_class.to_site([]) }.to raise_error(described_class::Error, /Input path/)
    expect do
      described_class.to_site([File.expand_path("../../../fixtures/site/collection.xml", __dir__)])
    end.to raise_error(described_class::Error, /Output directory/)
  end

  it "builds a site from one presentation XML" do
    Dir.mktmpdir do |dir|
      xml = File.expand_path("../../../fixtures/site/lantern-signal.presentation.xml", __dir__)
      # Its one link points into the other document, absent here: exit 1.
      expect(described_class.to_site([xml, "-o", dir])).to eq(1)
      expect(File).to exist(File.join(dir, "lantern-signal/clauses/1.html"))
    end
  end
end
