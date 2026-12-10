# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Util::FontWeights do
  # Fontist's shape for a located cut (Fontist::Font.weights_for). The path
  # plays no part in matching.
  def cut(style, weight = nil)
    { family: "Source Sans 3", style: style,
      path: "/fonts/SourceSans3-#{style.delete(' ')}.ttf", weight: weight }
  end

  describe ".match" do
    it "answers the exact cut, whatever else the family ships" do
      cuts = [cut("Regular", 400), cut("Medium", 500), cut("Bold", 700)]

      expect(described_class.match(cuts, 500)).to eq(500)
    end

    it "answers the one weight of the cuts that share it, upright and italic" do
      cuts = [cut("Regular", 400), cut("Italic", 400), cut("Bold", 700)]

      expect(described_class.match(cuts, 400)).to eq(400)
    end

    context "above 500, without an exact cut: the nearest heavier cut" do
      it "takes the next weight up" do
        cuts = [cut("Regular", 400), cut("Medium", 500), cut("Bold", 700)]

        expect(described_class.match(cuts, 600)).to eq(700)
      end

      it "takes the heaviest lighter cut when nothing is heavier" do
        cuts = [cut("Regular", 400), cut("Medium", 500)]

        expect(described_class.match(cuts, 600)).to eq(500)
      end
    end

    context "from 400 to 500, without an exact cut: up to 500, then down, then above 500" do
      it "prefers the 500 cut to a lighter one" do
        cuts = [cut("Regular", 400), cut("Medium", 500), cut("Bold", 700)]

        expect(described_class.match(cuts, 450)).to eq(500)
      end

      it "takes the heaviest lighter cut when none lies up to 500" do
        cuts = [cut("Light", 300), cut("Regular", 400), cut("Bold", 700)]

        expect(described_class.match(cuts, 450)).to eq(400)
      end

      it "takes the 500 cut in place of a 400 the family lacks" do
        cuts = [cut("Light", 300), cut("Medium", 500)]

        expect(described_class.match(cuts, 400)).to eq(500)
      end

      it "takes the lightest cut above 500 when neither search finds one" do
        cuts = [cut("SemiBold", 600), cut("Bold", 700)]

        expect(described_class.match(cuts, 400)).to eq(600)
      end
    end

    context "below 400, without an exact cut: the nearest lighter cut, then heavier" do
      it "takes the next weight down" do
        cuts = [cut("ExtraLight", 200), cut("Light", 300), cut("Regular", 400)]

        expect(described_class.match(cuts, 350)).to eq(300)
      end

      it "takes the next weight up when nothing is lighter" do
        cuts = [cut("Regular", 400), cut("Bold", 700)]

        expect(described_class.match(cuts, 300)).to eq(400)
      end
    end

    it "leaves the cuts fontist could not weigh out of the match" do
      cuts = [cut("Book"), cut("Bold", 700)]

      expect(described_class.match(cuts, 400)).to eq(700)
    end

    it "answers nil for a family without one weighed cut" do
      expect(described_class.match([], 400)).to be_nil
      expect(described_class.match([cut("Book"), cut("Text")], 400)).to be_nil
    end
  end
end
