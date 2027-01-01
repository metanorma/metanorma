require "spec_helper"

RSpec.describe Metanorma::Utils do
  it "applies smart formatting to ASCII text" do
    expect(described_class.smartformat("A - B A -- B A--B '80s '80' <A>"))
      .to eq "A — B A — B A—B ‘80s ‘80’ &lt;A&gt;"
  end

  it "applies smart formatting around CJK text" do
    expect(described_class.smartformat('注釈を"note to entry"としている。'))
      .to eq "注釈を“note to entry”としている。"
  end

  it "preserves inline markup while formatting its text runs" do
    expect(described_class.smartformat("9<sup>e</sup> réunion - A"))
      .to eq "9<sup>e</sup> réunion\u2009—\u2009A"
  end
end

RSpec.describe Metanorma::Utils::SmartFormat do
  it "applies the explicit typography rules" do
    expect(described_class.apply(
             "A -- B 'quoted' (c) 2020 Acme(R) 1x2 ... (tm)",
           ))
      .to eq "A\u2009—\u2009B ‘quoted’ © 2020 Acme® 1×2 … ™"
  end

  it "keeps an apostrophe before a two-digit year but opens a decade quote" do
    expect(described_class.apply("Security '06) and '80s and '80'"))
      .to eq("Security ’06) and ‘80s and ‘80’")
  end

  it "preserves plain text without allocating a replacement string" do
    text = "plain text with no special punctuation"
    expect(described_class.apply(text)).to equal(text)
  end

  it "does not load Sterile" do
    expect(defined?(Sterile)).to be_nil
  end

  it "declares a unique id and description for every rule" do
    ids = described_class::RULES.map(&:first)
    expect(ids).to eq(ids.uniq)
    expect(described_class::RULES).to all(satisfy { |rule|
      id, _guard, _pattern, _replacement, description = rule
      !id.empty? && !description.empty?
    })
  end
end
