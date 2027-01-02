require "spec_helper"

RSpec.describe Metanorma::I18n do
  # The CJK and French lanes re-parse and re-scan their input, and one
  # document repeats the same label thousands of times (every paragraph
  # label is a bare counter value): the result is memoised per source string.
  # A hit must answer a fresh string, because the caller keeps ownership of
  # the one it passes on.
  it "memoises a repeated CJK label and answers independent copies" do
    i18n = described_class.new("zh", "Hans")
    source = "<span class='fmt-element-name'>条</span> " \
             "<semx element='autonum' source='x'>1</semx>"
    expected = "<span class=\"fmt-element-name\">条</span>" \
               "<semx element=\"autonum\" source=\"x\">1</semx>"
    first = i18n.l10n(source.dup)
    expect(first).to eq expected
    first.replace("changed")
    expect(i18n.l10n(source.dup)).to eq expected
  end

  it "keeps distinct inputs apart in the CJK memo" do
    i18n = described_class.new("zh", "Hans")
    expect(i18n.l10n("条, 1")).to eq "条，1"
    expect(i18n.l10n("条, 2")).to eq "条，2"
    expect(i18n.l10n("<esc>条</esc>")).to eq "条"
  end

  it "localises the same French label consistently" do
    i18n = described_class.new("fr", "Latn")
    expected = "Article\u00a0: 3"
    expect(i18n.l10n("Article: 3")).to eq expected
    expect(i18n.l10n("Article: 3")).to eq expected
  end

  it "strips an esc wrapper that carries a namespace attribute" do
    i18n = described_class.new("ja", "Jpan")
    source = "<esc xmlns=\"https://www.metanorma.org/ns/standoc\">条</esc>"
    expect(i18n.l10n(source)).to eq "条"
  end
end
