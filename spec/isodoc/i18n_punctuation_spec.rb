require "spec_helper"

RSpec.describe Metanorma::I18n do
  # metanorma#1693: the pack keys delegate to the rhoella#158 roles — the
  # ja enumeration separator is the 中点 the tradition prescribes, and the
  # range marks follow the range forms.
  it "declares the JIS reading comma and the fullwidth range for Japanese" do
    punct = described_class.new("ja", "Jpan").punct
    expect(punct).to include("comma" => "，", "enum-comma" => "・",
                             "en-dash" => "～", "number-en-dash" => "～")
    expect(punct.values).not_to include("、", "〜")
  end

  it "declares the ideographic enumeration comma and the script's range for Chinese" do
    hans = described_class.new("zh", "Hans").punct
    expect(hans).to include("comma" => "，", "enum-comma" => "、",
                            "number-en-dash" => "～", "en-dash" => "—")
    hant = described_class.new("zh", "Hant").punct
    expect(hant).to include("comma" => "，", "enum-comma" => "、",
                            "number-en-dash" => "—", "en-dash" => "—")
  end

  it "switches the ja pack to the koumbun tradition under a binding" do
    koumbun = described_class.new("ja", "Jpan",
                                  punctuation: { profile: "jpn-Jpan",
                                                 variant: "koumbun" }).punct
    expect(koumbun).to include("comma" => [0x3001].pack("U"),
                               "open-quote" => [0x300C].pack("U"),
                               "open-nested-quote" => [0x300E].pack("U"))
  end

  it "switches the ja pack to the jis curly quotes under a binding" do
    jis = described_class.new("ja", "Jpan",
                              punctuation: { profile: "jpn-Jpan",
                                             variant: "jis" }).punct
    expect(jis).to include("comma" => [0xFF0C].pack("U"),
                           "open-quote" => [0x201C].pack("U"))
  end
end
