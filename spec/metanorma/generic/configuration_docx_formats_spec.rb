require "spec_helper"

# :doc is another name for :docx and is written as .docx
# (metanorma/metanorma#1545), whatever shape the generic formats take.
RSpec.describe Metanorma::Generic::Configuration do
  let(:config) { described_class.new }

  it "maps a string doc entry to the .docx extension" do
    config.formats = %w(html doc)
    config.default_formats
    expect(config.formats[:doc]).to eq "docx"
  end

  it "maps a symbol doc entry to the .docx extension" do
    config.formats = %i(html doc)
    config.default_formats
    expect(config.formats[:doc]).to eq "docx"
  end

  it "keeps symbol entries' other extensions as strings" do
    config.formats = %i(html doc)
    config.default_formats
    expect(config.formats[:html]).to eq "html"
  end

  it "maps doc to .docx in an existing format hash" do
    config.formats = { html: "html", doc: "doc" }.freeze
    config.default_formats
    expect(config.formats[:doc]).to eq "docx"
  end
end
