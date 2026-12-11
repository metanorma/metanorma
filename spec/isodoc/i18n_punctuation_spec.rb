require "spec_helper"

RSpec.describe IsoDoc::I18n do
  it "declares the JIS reading comma and the fullwidth range for Japanese" do
    punct = described_class.new("ja", "Jpan").punct
    expect(punct).to include("comma" => "，", "enum-comma" => "，",
                             "en-dash" => "～", "number-en-dash" => "～")
    expect(punct.values).not_to include("、", "〜")
  end

  it "declares the ideographic enumeration comma and the fullwidth numeric range for Chinese" do
    %w[Hans Hant].each do |script|
      punct = described_class.new("zh", script).punct
      expect(punct).to include("comma" => "，", "enum-comma" => "、",
                               "number-en-dash" => "～")
    end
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
