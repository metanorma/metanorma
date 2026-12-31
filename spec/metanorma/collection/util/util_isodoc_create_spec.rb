# frozen_string_literal: true

require_relative "../../../spec_helper"

require "metanorma"

RSpec.describe Metanorma::Collection::Util do
  it "creates the collection converter without the legacy HTML engine" do
    # The collection renderer calls #info, #docid_prefix and
    # #populate_template, which live on Metanorma::Presentation::Convert; the metadata
    # converter serves them, so the frozen IsoDoc::HtmlConvert is not used.
    conv = described_class.isodoc_create(:standoc, "en", "Latn", nil)

    expect(conv).to be_a(Metanorma::Collection::Util::MetadataConverter)
  end
end
