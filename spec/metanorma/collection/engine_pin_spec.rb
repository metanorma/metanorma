# frozen_string_literal: true

require "spec_helper"
require "metanorma/core/document_html_converter"

# Metanorma::Collection reads docids and metadata through the IsoDoc::Convert
# surface (#info, #docid_prefix, #populate_template), which the document HTML
# engine does not implement. The collection takes it from its own
# presentation-layer converter, never from an HTML engine, so it no longer
# needs the legacy IsoDoc::HtmlConvert (B6, metanorma/metanorma#1545).
RSpec.describe "Metanorma::Collection converter selection" do # rubocop:disable RSpec/DescribeClass
  let(:flavor) { :standoc }
  let(:metadata_converter) { Metanorma::Collection::Util::MetadataConverter }

  def manifest_isodoc(flavor)
    compile = instance_double(Metanorma::Compile, load_flavor: nil)
    collection = instance_double(Metanorma::Collection, compile: compile)
    manifest = Metanorma::Collection::Manifest.allocate
    { collection: collection, flavor: flavor, lang: "en",
      script: "Latn" }.each do |name, value|
      manifest.instance_variable_set(:"@#{name}", value)
    end
    manifest.send(:load_isodoc)
    manifest.instance_variable_get(:@isodoc)
  end

  describe "Util.load_isodoc" do
    subject(:conv) do
      Metanorma::Collection::Util.load_isodoc(flavor, presxml: false)
    end

    it { is_expected.to be_a(metadata_converter) }
    it { is_expected.not_to be_a(IsoDoc::HtmlConvert) }
    it { is_expected.not_to be_a(Metanorma::Core::DocumentHtmlConverter) }

    it "returns the flavor's presentation XML converter for presxml" do
      presxml = Metanorma::Collection::Util.load_isodoc(flavor, presxml: true)
      expect([presxml.is_a?(IsoDoc::PresentationXMLConvert),
              presxml.is_a?(metadata_converter)]).to eq([true, false])
    end
  end

  describe "Util.isodoc_create" do
    subject(:conv) do
      Metanorma::Collection::Util
        .isodoc_create(flavor, "en", "Latn", nil, presxml: false)
    end

    it "does not ask for an HTML engine" do
      allow(Metanorma::Core::Isodoc).to receive(:resolve_converter)
        .and_call_original
      conv
      expect(Metanorma::Core::Isodoc).not_to have_received(:resolve_converter)
    end

    it { is_expected.to be_a(metadata_converter) }
    it { is_expected.not_to be_a(IsoDoc::HtmlConvert) }
  end

  describe "Manifest#load_isodoc" do
    it "resolves to the metadata converter" do
      expect(manifest_isodoc(flavor)).to be_a(metadata_converter)
    end
  end
end
