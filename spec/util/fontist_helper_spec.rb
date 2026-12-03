# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Util::FontistHelper, :fontist do
  # Real Fontist behaviour, no stubbing: the manifest names a font that no
  # formula provides, which is the state a blocked download leaves behind.
  let(:missing_font) { "Metanorma Spec Nonexistent Font QWERTZ" }
  let(:processor) { Struct.new(:fonts_manifest).new(nil) }
  let(:source_attributes) { { fonts: missing_font } }

  describe ".location_manifest" do
    it "drops the missing font from the manifest, and names the cause" do
      manifest = nil

      expect do
        manifest = described_class.location_manifest(processor,
                                                     source_attributes)
      end.to output(/'#{missing_font}' is not available/).to_stdout

      expect(manifest).not_to include(missing_font)
    end

    it "keeps the error fatal when the caller passes false" do
      expect do
        described_class.location_manifest(
          processor, source_attributes, continue_without_fonts: false
        )
      end.to raise_error(Fontist::Errors::MissingFontError)
    end
  end

  describe ".install_fonts" do
    let(:options) { { install_fonts: true, agree_to_terms: true } }
    let(:cause) do
      "no fontist formula provides it"
    end
    let(:manifest_processor) do
      Struct.new(:fonts_manifest).new({ missing_font => nil })
    end

    it "reports a font it cannot provide without aborting the build" do
      report = /'#{missing_font}' could not be installed \(#{cause}\)/

      expect do
        described_class.install_fonts(manifest_processor, options)
      end.to output(report).to_stdout
    end

    it "names the recorded cause when the render reaches for that font" do
      described_class.install_fonts(manifest_processor, options)

      report = /'#{missing_font}' is not available \(#{cause}\)/

      expect do
        described_class.location_manifest(
          manifest_processor, {}, continue_without_fonts: true
        )
      end.to output(report).to_stdout
    end
  end
end
