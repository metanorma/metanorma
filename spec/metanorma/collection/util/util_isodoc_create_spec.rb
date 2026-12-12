# frozen_string_literal: true

require_relative "../../../spec_helper"

require "metanorma"

RSpec.describe Metanorma::Collection::Util do
  it "creates the collection converter using PresentationXMLConvert" do
    conv = described_class.isodoc_create(:standoc, "en", "Latn", nil)

    expect(conv).to be_a(IsoDoc::PresentationXMLConvert)
    expect(conv).to respond_to(:docid_prefix, :info, :populate_template)
  end
end
