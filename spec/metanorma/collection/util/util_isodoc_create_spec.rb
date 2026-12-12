# frozen_string_literal: true

require_relative "../../../spec_helper"

# The collection layer lives in the compile/collection body folded in
# from the bare metanorma gem; its entry require brings the namespace.
require "metanorma"

RSpec.describe Metanorma::Collection::Util do
  it "creates an IsoDoc converter supporting collection methods even when HtmlConvert is retired (#1665)" do
    conv = described_class.isodoc_create(:standoc, "en", "Latn", nil)

    expect(conv).to be_a(IsoDoc::Convert)
    expect(conv).not_to be_a(Metanorma::Core::DocumentHtmlConverter)
    expect(conv.docid_prefix("", +"ISO 1234")).to eq("ISO 1234")
  end

  it "loads an IsoDoc converter for manifest id lookup (#1665)" do
    conv = described_class.load_isodoc(:standoc)
    conv.i18n_init("en", "Latn", nil)

    expect(conv).to be_a(IsoDoc::Convert)
    expect(conv).not_to be_a(Metanorma::Core::DocumentHtmlConverter)
    expect(conv.docid_prefix("", +"ISO 1234")).to eq("ISO 1234")
  end
end
