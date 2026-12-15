require "spec_helper"

RSpec.describe Metanorma::Standoc::DocumentStyle do
  describe Metanorma::Standoc::DocumentStyle::NumbersConvention do
    # the named-forms shape: standoc-models#79 (metanorma#1705)
    let(:named) do
      described_class.new(
        { "decimal_sign" => { "default" => "comma",
                              "forms" => { "comma" => {}, "point" => {} } } },
        identifier: "en-iso",
      )
    end

    it "resolves the default when the document names none" do
      expect(named.resolve(nil)).to eq "comma"
    end

    it "resolves an admitted form the document names" do
      expect(named.resolve("point")).to eq "point"
      expect(named.admitted?("point")).to be true
    end

    it "fails loudly naming the profile's admitted forms" do
      expect { named.resolve("slash") }
        .to raise_error(Metanorma::Standoc::DocumentStyle::DecimalSignError,
                        /"slash".*en-iso.*admits comma, point/)
    end

    it "rejects a profile default outside the model's sign space" do
      expect do
        described_class.new({ "decimal_sign" => { "default" => "middle-dot",
                                                  "forms" => {} } })
      end.to raise_error(Metanorma::Standoc::DocumentStyle::DecimalSignError,
                         /"middle-dot".*comma, point/)
    end

    # the scalar shape predates standoc-models#79
    it "treats a scalar sign as default and sole admitted form" do
      scalar = described_class.new({ "decimal_sign" => "point" })
      expect(scalar.resolve(nil)).to eq "point"
      expect(scalar.admitted?("comma")).to be false
      expect { scalar.resolve("comma") }
        .to raise_error(Metanorma::Standoc::DocumentStyle::DecimalSignError)
    end

    # gb-2020 / jis-2019 carry no numbers block
    it "loads empty when the profile states no numbers convention" do
      bare = described_class.new(nil, identifier: "gb-2020")
      expect(bare).to be_empty
      expect(bare.resolve(nil)).to be_nil
      expect(bare.admitted?("comma")).to be true
      expect { bare.resolve("slash") }
        .to raise_error(Metanorma::Standoc::DocumentStyle::DecimalSignError,
                        /"slash".*comma, point/)
    end
  end

  describe Metanorma::Standoc::DocumentStyle::Profile do
    let(:fixture) do
      File.expand_path("../fixtures/document-style/en-iso.yml", __dir__)
    end

    it "loads a profile and resolves its numbers convention" do
      profile = described_class.load(fixture)
      expect(profile.identifier).to eq "en-iso"
      expect(profile.decimal_sign(nil)).to eq "comma"
      expect(profile.decimal_sign("point")).to eq "point"
    end

    it "fails loudly on a missing profile file" do
      expect { described_class.load("/nonexistent/style.yml") }
        .to raise_error(Metanorma::Standoc::DocumentStyle::ProfileError,
                        %r{not found: /nonexistent/style.yml})
    end
  end

  it "maps the sign names onto the formatter's decimal bytes" do
    expect(described_class::SIGNS).to eq("comma" => ",", "point" => ".")
  end
end
