# frozen_string_literal: true

require_relative "../spec_helper"

# A diagram hotspot link must be suffixed by the same rule as the anchors:
# an anchor already ending in the document suffix is left as it is
# (Util.add_suffix_to_attrs), so its hotspot must not gain a second one.
RSpec.describe Metanorma::Collection::XrefProcess do
  def svgmap_targets(doc_suffix)
    xml = moxml_tree(<<~XML)
      <doc xmlns="http://riboseinc.com/isoxml"><figure id="f">
        <svg xmlns="http://www.w3.org/2000/svg">
          <a href="#red_gadget"/><a href="#red_lamp"/>
        </svg></figure></doc>
    XML
    described_class.instance_variable_set(:@isodoc, Metanorma::Presentation::Convert.new({}))
    described_class.svg_preprocess(xml, doc_suffix, false)
    xml.xpath("//xmlns:target").to_h do |t|
      [t["href"], t.at("./xmlns:xref")["target"]]
    end
  end

  it "does not add the document suffix to a hotspot target that has it" do
    expect(svgmap_targets("gadget")).to eq(
      "red_gadget" => "red_gadget", "red_lamp" => "red_lamp_gadget",
    )
  end
end
