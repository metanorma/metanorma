# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "bibliography" do
  let(:bibliography_xml) do
    <<~XML
      <bibliography>
        <references id="_normative_references" normative="true"
                    obligation="informative">
          <title>Normative references</title>
          <bibitem id="ISO712">
            <title format="text/plain">Cereals and cereal products</title>
            <docidentifier type="ISO">ISO 712</docidentifier>
          </bibitem>
          <bibitem id="ref1">
            <formattedref>Standard No 167</formattedref>
            <docidentifier type="ICC">ICC/167</docidentifier>
          </bibitem>
        </references>
      </bibliography>
    XML
  end

  let(:adoc) { adoc_for(bibliography_xml) }

  it "renders a bibliography section with its anchor and title" do
    expect(adoc).to include("[[_normative_references]]")
    expect(adoc).to include("[bibliography]")
    expect(adoc).to include("== Normative references")
  end

  it "renders bibliography entries with anchor and document id" do
    expect(adoc).to include(
      "* [[[ISO712,ISO 712]]], Cereals and cereal products",
    )
    expect(adoc).to include("* [[[ref1,ICC/167]]], Standard No 167")
  end
end
