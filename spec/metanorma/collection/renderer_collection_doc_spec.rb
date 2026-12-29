require "spec_helper"
require "metanorma/docx"

RSpec.describe Metanorma::Collection::Renderer do
  let(:renderer) { described_class.allocate }
  let(:pdf) { instance_double(IsoDoc::XslfoPdfConvert, convert: nil) }
  let(:word) { instance_double(Metanorma::Docx::Adapter, convert_collection: nil) }

  before do
    renderer.instance_variable_set(:@outdir, "out")
    allow(renderer).to receive_messages(
      concatenate_outputs_prep: ["out/collection.presentation.xml", {}],
      pdfconv: pdf, bilingual_output: nil
    )
    allow(Metanorma::Docx::Adapter).to receive(:new).and_return(word)
    allow(Metanorma::Util).to receive(:log)
  end

  it "converts the combined presentation XML once for both Word aliases" do
    renderer.send(:concatenate_outputs, format: %i[presentation doc docx])
    expect(word).to have_received(:convert_collection)
      .with("out/collection.presentation.xml", "out/collection.docx").once
  end

  it "still builds the PDF output in a :doc run" do
    renderer.send(:concatenate_outputs, format: %i[presentation doc pdf])
    expect(pdf).to have_received(:convert)
      .with("out/collection.presentation.xml")
  end

  it "still builds the bilingual output in a :doc run" do
    renderer.send(:concatenate_outputs, format: %i[presentation doc pdf])
    expect(renderer).to have_received(:bilingual_output)
  end

  it "does not build Word output for a PDF run" do
    renderer.send(:concatenate_outputs, format: %i[presentation pdf])
    expect(word).not_to have_received(:convert_collection)
  end

  it "does not warn when :doc is not requested" do
    renderer.send(:concatenate_outputs, format: %i[presentation pdf])
    expect(Metanorma::Util).not_to have_received(:log)
  end
end
