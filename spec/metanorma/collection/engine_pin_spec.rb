# frozen_string_literal: true

require "spec_helper"
require "metanorma/core/document_html_converter"

# Metanorma::Collection renders through the legacy IsoDoc surface (#info,
# #docid_prefix, #populate_template), which the document HTML engine does
# not implement. The flavor default is :document, so each collection entry
# point must pin html_engine: :isodoc itself (metanorma/bipm-si-brochure#327).
RSpec.describe "Metanorma::Collection engine pin" do # rubocop:disable RSpec/DescribeClass
  let(:flavor) { :standoc }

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

  it "has a flavor default of the document engine (the pin is not a no-op)" do
    expect(Metanorma::Core::Flavors.table
      .engine_for(flavor, kind: :html_engine)).to eq(:document)
  end

  describe "Util.load_isodoc" do
    subject(:conv) do
      Metanorma::Collection::Util.load_isodoc(flavor, presxml: false)
    end

    it { is_expected.to be_a(IsoDoc::HtmlConvert) }
    it { is_expected.not_to be_a(Metanorma::Core::DocumentHtmlConverter) }
  end

  describe "Util.isodoc_create" do
    subject(:conv) do
      Metanorma::Collection::Util
        .isodoc_create(flavor, "en", "Latn", nil, presxml: false)
    end

    it "asks Isodoc.create for the isodoc engine" do
      allow(Metanorma::Core::Isodoc).to receive(:create).and_return(:conv)
      Metanorma::Collection::Util.isodoc_create(flavor, "en", "Latn", nil,
                                                presxml: false)
      expect(Metanorma::Core::Isodoc).to have_received(:create)
        .with(flavor, hash_including(html_engine: :isodoc))
    end

    it { is_expected.to be_a(IsoDoc::HtmlConvert) }
    it { is_expected.not_to be_a(Metanorma::Core::DocumentHtmlConverter) }
  end

  describe "Manifest#load_isodoc" do
    it "resolves to the IsoDoc converter" do
      expect(manifest_isodoc(flavor)).to be_a(IsoDoc::HtmlConvert)
    end
  end
end
