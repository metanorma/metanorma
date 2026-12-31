require_relative "../../spec_helper"

RSpec.describe Metanorma::Core::NullSyntaxHighlighterFactory do
  it "returns nil for any requested highlighter" do
    expect(described_class.create("html-pipeline")).to be_nil
    expect(described_class.create("semalume", "html5", document: nil)).to be_nil
  end
end
