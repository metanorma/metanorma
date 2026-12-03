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

  # Real fontist against a family the suite installs as compile_spec does for
  # the ISO manifest: Cambria ships Regular and Italic at 400, Bold and Bold
  # Italic at 700, so a declared weight selects among real cuts.
  describe "a weights declaration" do
    let(:family) { "Cambria" }
    let(:processor) { Struct.new(:fonts_manifest).new({ family => weights }) }
    let(:options) { { install_fonts: true, agree_to_terms: true } }

    def weights_of(manifest)
      manifest[family].transform_values { |entry| entry["weight"] }
    end

    before(:all) do
      Fontist::Manifest.from_hash({ "Cambria" => nil }).install(
        confirmation: "yes", no_progress: true,
      )
    end

    context "naming a cut the family ships" do
      let(:weights) { [700] }

      it "hands over the cuts at that weight, each carrying it" do
        manifest = described_class.location_manifest(processor, {})

        expect(weights_of(manifest)).to eq("Bold" => 700, "Bold Italic" => 700)
      end
    end

    context "naming a cut the family lacks" do
      let(:weights) { [500] }

      it "hands over the nearest cut by the CSS rule, and says so" do
        manifest = nil

        expect do
          manifest = described_class.location_manifest(processor, {})
        end.to output(/'Cambria' has no 500 cut .* uses its 400 cut/).to_stdout

        expect(weights_of(manifest)).to eq("Regular" => 400, "Italic" => 400)
      end
    end

    context "naming several cuts" do
      let(:weights) { [400, 700] }

      it "hands over every cut at those weights" do
        manifest = described_class.location_manifest(processor, {})

        expect(weights_of(manifest)).to eq(
          "Regular" => 400, "Italic" => 400,
          "Bold" => 700, "Bold Italic" => 700,
        )
      end

      it "installs the family's whole default set" do
        installed = described_class.install_fonts(processor, options)

        expect(installed[family].keys).to include("Regular", "Bold")
      end
    end

    context "absent, the default set" do
      let(:weights) { nil }

      it "hands the family over as located, without weights" do
        manifest = described_class.location_manifest(processor, {})

        expect(manifest[family].keys)
          .to contain_exactly("Regular", "Italic", "Bold", "Bold Italic")
        expect(weights_of(manifest).values).to all(be_nil)
      end
    end

    context "mixing weights and style names" do
      let(:weights) { [400, "Bold"] }

      it "is refused before any lookup" do
        expect { described_class.location_manifest(processor, {}) }
          .to raise_error(ArgumentError, /mixes font weights and style names/)
      end
    end

    context "under a fontist that cannot weigh cuts" do
      let(:weights) { [700] }

      before { stub_const("Fontist::VERSION", "3.0.44") }

      it "hands the family over as located, without weights" do
        manifest = described_class.location_manifest(processor, {})

        expect(manifest[family].keys)
          .to contain_exactly("Regular", "Italic", "Bold", "Bold Italic")
        expect(weights_of(manifest).values).to all(be_nil)
      end
    end
  end
end
