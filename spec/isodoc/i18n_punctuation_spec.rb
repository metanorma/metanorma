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
end
