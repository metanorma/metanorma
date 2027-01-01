require "spec_helper"

RSpec.describe Metanorma::Presentation::Xref do
  it "localises a bibitem anchor added after the first parse" do
    xrefs = new_xrefs
    docxml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="c1"><title>Clause</title><p>Text.</p></clause>
        </sections>
      </iso-standard>
    XML

    xrefs.parse(moxml_tree(docxml))
    xrefs.get["ref1"] = { xref: "<esc>[1]</esc>", type: "bibitem" }
    xrefs.parse(moxml_tree(docxml))

    expect(xrefs.anchor("ref1", :xref)).to eq("[1]")
  end
end
