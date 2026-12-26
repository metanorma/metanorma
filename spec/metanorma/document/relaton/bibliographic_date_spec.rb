# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Relaton::BibliographicDate do
  let(:item_class) do
    Metanorma::Document::Components::BibData::BibliographicItem
  end

  def item_xml(date)
    item_class.new(date: [date]).to_xml
  end

  # metanorma#1971: from:/to:/on: are declared DateTime (the Relaton::DateTime
  # model), and a Ruby Date/DateTime is the normal way to fill them. Before
  # self.cast, the raw Ruby value sat in the attribute and to_xml applied the
  # model's mapping to it: NoMethodError: undefined method 'text' for DateTime.
  it "serializes from: given as a Ruby DateTime" do
    xml = item_xml(described_class.new(
                     type: "published",
                     from: ::DateTime.parse("2026-12-23"),
                   ))
    expect(xml).to include("<from>2026-12-23T00:00:00+00:00</from>")
  end

  it "serializes on: given as a Ruby Date and to: as a Ruby Time" do
    xml = item_xml(described_class.new(
                     type: "published",
                     on: ::Date.parse("2026-12-24"),
                     to: ::Time.utc(2026, 12, 25, 8, 30, 0),
                   ))
    expect(xml).to include("<on>2026-12-24</on>")
    expect(xml).to include("<to>2026-12-25T08:30:00Z</to>")
  end

  it "round-trips the cast value" do
    xml = item_xml(described_class.new(
                     type: "published",
                     from: ::DateTime.parse("2026-12-23"),
                   ))
    parsed = item_class.from_xml(xml).date.first
    expect(parsed.from.content).to eq "2026-12-23T00:00:00+00:00"
  end

  it "keeps the text form and the format attribute" do
    xml = item_xml(described_class.new(
                     type: "published", format: "ddMMMyyyy", text: "I.2019",
                   ))
    expect(xml).to include('<date type="published" format="ddMMMyyyy">I.2019</date>')
    expect(item_class.from_xml(xml).date.first.text).to eq "I.2019"
  end
end
