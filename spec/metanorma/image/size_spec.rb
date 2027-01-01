# frozen_string_literal: true

require "metanorma/image"

RSpec.describe Metanorma::Image::Size do
  describe ".parse_px" do
    it "reads bare numbers and px as pixels" do
      expect(described_class.parse_px("200")).to eq 200.0
      expect(described_class.parse_px("200.5")).to eq 200.5
      expect(described_class.parse_px("12px")).to eq 12.0
    end

    it "converts absolute units at 96 dpi" do
      expect(described_class.parse_px("72pt")).to eq 96.0
      expect(described_class.parse_px("1in")).to eq 96.0
      expect(described_class.parse_px("2.54cm")).to be_within(1e-9).of(96.0)
      expect(described_class.parse_px("25.4mm")).to be_within(1e-9).of(96.0)
      expect(described_class.parse_px("6pc")).to eq 96.0
      expect(described_class.parse_px("101.6q")).to be_within(1e-9).of(96.0)
    end

    it "applies a caller-supplied default unit to a bare number" do
      expect(described_class.parse_px("72", default_unit: "pt")).to eq 96.0
      expect(described_class.parse_px("1", default_unit: :in)).to eq 96.0
      expect(described_class.parse_px("10", default_unit: :mm))
        .to be_within(1e-9).of(10 * 96 / 25.4)
      expect { described_class.parse_px("10", default_unit: :furlong) }
        .to raise_error(ArgumentError)
    end

    it "resolves percentages against the supplied axis length" do
      expect(described_class.parse_px("50%", percent_of: 200)).to eq 100.0
      expect(described_class.parse_px("50%")).to be_nil
    end

    it "returns nil for auto, blank, unknown units and unparseable values" do
      expect(described_class.parse_px("auto")).to be_nil
      expect(described_class.parse_px("")).to be_nil
      expect(described_class.parse_px("10em")).to be_nil
      expect(described_class.parse_px("wide")).to be_nil
      expect(described_class.parse_px(nil)).to be_nil
    end

    it "applies the CSS rounding rule (px/% truncate, physical units round)" do
      expect(described_class.parse_px("200.9", rounding: :css)).to eq 200
      expect(described_class.parse_px("50.9%", percent_of: 200,
                                             rounding: :css)).to eq 101
      expect(described_class.parse_px("10.5cm", rounding: :css))
        .to eq((10.5 * 96 / 2.54).round)
    end

    it "rejects zero and negative sizes when positive is asked" do
      expect(described_class.parse_px("0", positive: true)).to be_nil
      expect(described_class.parse_px("0px", positive: true)).to be_nil
      expect(described_class.parse_px("-5px", positive: true)).to be_nil
      expect(described_class.parse_px("5px", positive: true)).to eq 5.0
    end

    it "keeps zero and signed negatives unless positive is asked" do
      expect(described_class.parse_px("0")).to eq 0.0
      expect(described_class.parse_px("-5px")).to eq(-5.0)
      expect(described_class.parse_px("12.3.4px")).to be_nil
    end
  end

  describe ".parse_emu" do
    it "parses bare numbers as pixels in EMU" do
      expect(described_class.parse_emu("200")).to eq 1_905_000
      expect(described_class.parse_emu("0")).to eq 0
    end

    it "parses absolute units into EMU" do
      expect(described_class.parse_emu("72pt")).to eq 914_400
      expect(described_class.parse_emu("100px")).to eq 952_500
      expect(described_class.parse_emu("1cm")).to eq 360_000
      expect(described_class.parse_emu("1in")).to eq 914_400
      expect(described_class.parse_emu("10mm")).to eq 360_000
      expect(described_class.parse_emu("6pc")).to eq 914_400
    end

    it "applies a caller-supplied default unit to a bare number" do
      expect(described_class.parse_emu("200", default_unit: :px))
        .to eq 1_905_000
      expect(described_class.parse_emu("72", default_unit: :pt))
        .to eq 914_400
      expect(described_class.parse_emu("500", default_unit: :twips))
        .to eq 317_500
      expect(described_class.parse_emu("1", default_unit: :cm))
        .to eq 360_000
      expect { described_class.parse_emu("1", default_unit: :furlong) }
        .to raise_error(ArgumentError)
    end

    it "returns nil for auto and nil" do
      expect(described_class.parse_emu("auto")).to be_nil
      expect(described_class.parse_emu(nil)).to be_nil
    end
  end

  describe "unit conversions" do
    it "converts pixels to EMU and twips" do
      size = described_class.new(200, 100)
      expect(size.to_emu(rounding: :round).to_a).to eq [1_905_000, 952_500]
      expect(size.to_twips(rounding: :round).to_a).to eq [3000, 1500]
    end

    it "converts EMU back to pixels" do
      size = described_class.new(1_905_000, 952_500, unit: :emu)
      expect(size.to_px(rounding: :round).to_a).to eq [200, 100]
    end

    it "converts between physical units and EMU" do
      size = described_class.new(96, 192)
      expect(size.to_in.to_a).to eq [1.0, 2.0]
      expect(size.to_pt(rounding: :round).to_a).to eq [72, 144]
      expect(size.to_cm.to_a[0]).to be_within(1e-9).of(2.54)
      expect(size.to_mm.to_a[0]).to be_within(1e-9).of(25.4)
      expect(size.to_twips(rounding: :round).to_a).to eq [1440, 2880]
      expect(size.to_emu(rounding: :round).to_a).to eq [914_400, 1_828_800]
    end

    it "preserves nil sides and the unit" do
      size = described_class.new(300, nil)
      converted = size.to_emu(rounding: :round)
      expect(converted.unit).to eq :emu
      expect(converted.to_a).to eq [2_857_500, nil]
    end
  end

  describe "#fill" do
    let(:intrinsic) { described_class.new(1511, 506) }

    it "derives the missing height from the width and aspect ratio" do
      filled = described_class.new(300, nil).fill(intrinsic)
      expect(filled.width).to eq 300
      expect(filled.height).to be_within(1e-9).of(300 * 506.0 / 1511)
    end

    it "derives the missing width from the height" do
      filled = described_class.new(nil, 100).fill(intrinsic)
      expect(filled.height).to eq 100
      expect(filled.width).to be_within(1e-9).of(100 * 1511.0 / 506)
    end

    it "treats zero as missing only when zero_as_missing is set" do
      expect(described_class.new(0, 100).fill(intrinsic).width).to eq 0
      expect(described_class.new(0, 100).fill(intrinsic, zero_as_missing: true)
        .width).to be_within(1e-9).of(100 * 1511.0 / 506)
    end

    it "leaves a size with both sides missing unchanged" do
      size = described_class.new(nil, nil)
      expect(size.fill(intrinsic)).to eq size
    end

    it "rounds the derived side when rounding is given" do
      filled = described_class.new(300, nil, unit: :emu).fill(
        described_class.new(1511, 506, unit: :emu), rounding: :round,
      )
      expect(filled.height).to eq((300 * 506.0 / 1511).round)
    end

    it "returns the size unchanged when the intrinsic size is unknown" do
      size = described_class.new(300, nil)
      expect(size.fill(nil)).to eq size
      expect(size.fill(described_class.new(nil, 506))).to eq size
    end
  end

  describe "#shrink_to_fit" do
    it "returns the size unchanged when it fits" do
      size = described_class.new(200, 100)
      expect(size.shrink_to_fit(300, 300)).to eq size
    end

    it "caps height first, then width, preserving the aspect ratio" do
      shrunk = described_class.new(4000, 2000).shrink_to_fit(1000, 1500)
      expect(shrunk.to_a).to eq [1000, 500]
    end

    it "rounds up the derived side with the default ceil rounding" do
      shrunk = described_class.new(1001, 2000).shrink_to_fit(1000, 1500)
      expect(shrunk.to_a).to eq [751, 1500]
    end
  end

  describe "#fit_within" do
    it "scales by the tighter bound and lands that side on its limit" do
      fitted = described_class.new(300, 100).fit_within(225, 333.333)
      expect(fitted.width).to eq 225
      expect(fitted.height).to be_within(1e-9).of(75.0)
    end

    it "truncates the derived side with :truncate" do
      filled = described_class.new(15_110_000, 5_060_000, unit: :emu)
      fitted = filled.fit_within(6_000_000, 6_000_000, rounding: :truncate)
      expect(fitted.width).to eq 6_000_000
      expect(fitted.height).to eq((5_060_000 * (6_000_000.0 / 15_110_000)).to_i)
    end

    it "leaves a size inside the box unchanged" do
      size = described_class.new(200, 100)
      expect(size.fit_within(300, 300)).to eq size
    end

    it "can clamp each side independently when preserve_ratio is false" do
      fitted = described_class.new(400, 200).fit_within(300, 300,
                                                         preserve_ratio: false)
      expect(fitted.to_a).to eq [300, 200]
    end
  end

  describe "legacy sizing examples" do
    it "matches the ITU DOCX EMU sizing and page cap" do
      expect(described_class.new(200, 100).to_emu(rounding: :round).to_a)
        .to eq [200 * 9525, 100 * 9525]
      small = described_class.new(200, 100)
        .shrink_to_fit(100, 90, rounding: :floor)
      expect(small.to_a).to eq [100, 50]
    end

    it "matches the OGC DOCX px fit" do
      fitted = described_class.new(1400.0, 140.0)
        .fit_within(9752.fdiv(15), 11_000.fdiv(15))
      expect(fitted.width).to be_within(1e-9).of(650.1333333333333)
      expect(fitted.height).to be_within(1e-9).of(65.01333333333334)
    end

    it "matches the ISO resolved_image_dimensions fill and 6M EMU cap" do
      intrinsic = described_class.new(922 * 9525, 776 * 9525, unit: :emu)
      filled = described_class.new(200 * 9525, nil, unit: :emu)
        .fill(intrinsic, rounding: :round)
      expect(filled.to_a).to eq [200 * 9525, 1_603_341]
      capped = intrinsic.fit_within(6_000_000, 6_000_000,
                                    rounding: :truncate)
      expect(capped.to_a)
        .to eq [6_000_000, (776 * 9525 * (6_000_000.0 / (922 * 9525))).to_i]
    end
  end
end
