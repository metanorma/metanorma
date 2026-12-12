# frozen_string_literal: true

require_relative "../../../spec_helper"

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

    # IsoDoc::HtmlConvert is the legacy standoc collection converter; the
    # document HTML engine would resolve here without the per-call pin.
    expect(conv).to be_a(IsoDoc::HtmlConvert)
  end
end
