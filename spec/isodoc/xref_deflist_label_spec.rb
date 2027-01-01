require "spec_helper"

RSpec.describe Metanorma::Presentation::Xref do
  it "builds a well-formed definition list term anchor label" do
    xrefs = new_xrefs
    doc = Moxml.parse(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <sections><clause id="c1"><definitions id="d1">
          <dl id="d2"><dt id="t1">term</dt><dd><p>definition</p></dd></dl>
        </definitions></clause></sections>
      </metanorma>
    XML
    list_anchor = {
      xref: "<span class='fmt-element-name'>Definition List</span>",
      container: "d2",
    }
    label = xrefs.deflist_term_anchor_lbl(doc.at("//xmlns:dt"), list_anchor)

    expect(label).to eq(
      "<span class='fmt-element-name'>Definition List</span>" \
      "<span class='fmt-autonum-delim'><esc>:</esc></span> " \
      "<semx element='autonum' source='t1'>term</semx>",
    )
    expect { Moxml::DocumentFragment.parse(label) }.not_to raise_error
  end
end
