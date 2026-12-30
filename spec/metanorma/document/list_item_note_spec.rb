# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Document::Components::Lists::ListItem do
  it "serializes a list-item note once as note, not also as termnote" do
    item = described_class.from_xml(<<~XML)
      <li id="_li1" xmlns="https://www.metanorma.org/ns/standoc">
        <p id="_p1">Item.</p>
        <note id="_n1"><p id="_np1">Body.</p></note>
      </li>
    XML

    xml = item.to_xml
    expect(xml.scan("<note ").length).to eq(1)
    expect(xml).not_to include("<termnote")
  end

  it "round-trips a termnote inside a list item" do
    item = described_class.from_xml(<<~XML)
      <li id="_li1" xmlns="https://www.metanorma.org/ns/standoc">
        <p id="_p1">Term.</p>
        <termnote id="_n1"><p id="_np1">Note.</p></termnote>
      </li>
    XML

    expect(Array(item.termnote).map(&:id)).to eq(["_n1"])
    expect(item.to_xml).to include("<termnote")
    expect(item.to_xml).not_to include("<note ")
  end
end
