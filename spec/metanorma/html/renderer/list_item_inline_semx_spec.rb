# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# Index entries are list items with presented inline content directly in
# the item: "term, <semx><fmt-xref>3.1</fmt-xref></semx>".
RSpec.describe "HTML renderer list item inline content" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }

  it "keeps the cross-reference of an index entry" do
    list = Metanorma::Document::Components::Lists::UnorderedList.from_xml(<<~XML)
      <ul><li id="i1">audit, <xref target="t1" id="x1"/><semx element="xref" source="x1"><fmt-xref target="t1">3.4.1</fmt-xref></semx></li></ul>
    XML
    expect(renderer.render_unordered_list(list)).to include("audit,", "3.4.1")
  end
end
