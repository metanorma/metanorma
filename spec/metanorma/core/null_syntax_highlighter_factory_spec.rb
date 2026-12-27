require_relative "../../spec_helper"

RSpec.describe Metanorma::Core::NullSyntaxHighlighterFactory do
  it "returns nil for any requested highlighter" do
    expect(described_class.create("html-pipeline")).to be_nil
    expect(described_class.create("semalume", "html5", document: nil)).to be_nil
  end

  it "is passed by Metanorma::Input::Asciidoc#process" do
    seen = nil
    allow(Asciidoctor).to receive(:convert) do |_file, opts|
      seen = opts
      ""
    end
    Metanorma::Input::Asciidoc.new.process("= T\n", "t.adoc", :generic,
                                           output_dir: "/tmp", novalid: true)
    expect(seen[:syntax_highlighter_factory]).to eq described_class
  end

  it "is passed by Metanorma::Core::Boilerplate.isolated_asciidoctor_convert" do
    seen = nil
    allow(Asciidoctor).to receive(:convert) do |_content, opts|
      seen = opts
      ""
    end
    Metanorma::Core::Boilerplate.isolated_asciidoctor_convert(
      "= X", backend: :html5
    )
    expect(seen[:syntax_highlighter_factory]).to eq described_class
  end
end
