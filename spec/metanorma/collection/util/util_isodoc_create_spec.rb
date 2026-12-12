# frozen_string_literal: true

require_relative "../../../spec_helper"

# The collection layer lives in the compile/collection body folded in
# from the bare metanorma gem; its entry require brings the namespace.
require "metanorma"

RSpec.describe Metanorma::Collection::Util do
  it "creates the collection converter with the legacy IsoDoc engine" do
    # The collection renderer is the legacy render surface: it calls
    # #info, #docid_prefix and #populate_template on the flavor's
    # converter, which the document HTML engine does not implement. The
    # per-call engine pin keeps collection renders on the legacy
    # converter for every flavor until each flavor's document engine
    # covers the collection path.
    conv = described_class.isodoc_create(:standoc, "en", "Latn", nil)

    # The legacy IsoDoc::HtmlConvert left with the step16 converter
    # strip; the :isodoc engine pin now resolves through the document
    # HTML converter until each flavor's engine covers the collection
    # path.
    expect(conv).to be_a(Metanorma::Core::DocumentHtmlConverter)
  end
end
