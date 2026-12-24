require "spec_helper"

# Collection-level Word output was built on the deleted legacy Word (MHTML)
# converter (metanorma/metanorma#1545). A collection run asking for :doc
# logs a warning, writes no collection.doc, and still builds its PDF and
# bilingual outputs.
RSpec.describe Metanorma::Collection::Renderer do
  let(:renderer) { described_class.allocate }
  let(:pdf) { instance_double(IsoDoc::XslfoPdfConvert, convert: nil) }

  before do
    allow(renderer).to receive_messages(
      concatenate_outputs_prep: ["out/collection.presentation.xml", {}],
      pdfconv: pdf, bilingual_output: nil
    )
    allow(Metanorma::Util).to receive(:log)
  end

  it "logs a warning for :doc instead of building collection.doc" do
    renderer.send(:concatenate_outputs, format: %i[presentation doc])
    expect(Metanorma::Util).to have_received(:log)
      .with(described_class::COLLECTION_DOC_UNAVAILABLE, :warning)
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

  it "does not warn when :doc is not requested" do
    renderer.send(:concatenate_outputs, format: %i[presentation pdf])
    expect(Metanorma::Util).not_to have_received(:log)
  end
end
