require "spec_helper"
require "metanorma/docx"

# :doc is another name for :docx: the converter never writes DOCX content
# to a .doc file (metanorma/metanorma#1545).
RSpec.describe Metanorma::Docx::Converter do
  before { allow(Metanorma::Docx).to receive(:convert) }

  it "writes a .doc target as .docx" do
    out = described_class.new.convert("in.presentation.xml", "<x/>", nil,
                                      "out/doc1.doc")
    expect(out).to eq "out/doc1.docx"
  end

  it "passes the .docx path to the core converter" do
    described_class.new.convert("in.presentation.xml", "<x/>", nil, "a.DOC")
    expect(Metanorma::Docx).to have_received(:convert).with("<x/>", "a.docx")
  end

  it "keeps a .docx target as it is" do
    out = described_class.new.convert("in.xml", "<x/>", nil, "a.docx")
    expect(out).to eq "a.docx"
  end

  it "names the output after the input when no target is given" do
    out = described_class.new.convert("dir/in.presentation.xml")
    expect(out).to eq "dir/in.docx"
  end
end
