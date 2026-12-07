# frozen_string_literal: true

require "spec_helper"

# Cross-reference targets (xs:IDREF must resolve to an emitted id):
#
# * a forward reference to a figure in the introduction — the id walk
#   visits the preface sections before the body;
# * a reference by anchor to an element that keeps a generated id — the
#   anchor maps to the emitted id;
# * a reference to an anchor the document does not carry (the source
#   conversion dropped it) — the reference degrades to its rendered text.
RSpec.describe "STS cross-reference targets" do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :xref_targets_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Cross-references</title>
          <language>en</language>
        </bibdata>
        <preface>
          <introduction id="_intro" obligation="informative"><title>Introduction</title>
            <p id="_p1">The framework is shown in <xref target="fig-1" id="_x1"></xref><semx element="xref" source="_x1"><fmt-xref target="fig-1">Figure 1</fmt-xref></semx>.</p>
            <figure id="fig-1" anchor="fig-1">
              <name>Framework</name>
              <image id="_img1" mimetype="image/png" filename="framework.png"/>
            </figure>
          </introduction>
        </preface>
        <sections>
          <clause id="_scope" obligation="normative"><title>Scope</title>
            <p id="_p2">Measured as given in <xref target="table1" id="_x2"></xref><semx element="xref" source="_x2"><fmt-xref target="table1">[table1]</fmt-xref></semx>.</p>
            <p id="_p3">Recorded per <xref target="tab-kept" id="_x3"></xref><semx element="xref" source="_x3"><fmt-xref target="tab-kept">Table 1</fmt-xref></semx>.</p>
            <table id="_t1" anchor="tab-kept"><name>Table 1 — Record</name>
              <tbody><tr><td>Value</td></tr></tbody>
            </table>
            <p id="_p4">The model in <xref target="figure_1" id="_x4"></xref><semx element="xref" source="_x4"><fmt-xref target="figure_1">Figure 1</fmt-xref></semx> is not reproduced.</p>
            <sourcecode id="figure_1" anchor="figure_1"><name>Model</name>NOT REPRODUCED: see the PDF.</sourcecode>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  it "resolves a forward reference to a figure in the introduction to the numbered id" do
    expect(sts_xml).to include('<fig id="fig_1"', '<xref ref-type="fig" rid="fig_1">Figure 1</xref>')
  end

  it "resolves a reference by anchor to an element that keeps a generated id" do
    expect(sts_xml).to include('<xref ref-type="table" rid="_t1">Table 1</xref>')
  end

  it "degrades a reference to an anchor the document does not carry to its text" do
    expect(sts_xml).not_to include('rid="table1"')
    expect(sts_xml).to include("Measured as given in [table1].")
  end

  it "resolves a reference to a sourcecode block, which keeps its id" do
    expect(sts_xml).to include('<preformat id="figure_1">')
    expect(sts_xml).to include('<xref ref-type="table" rid="figure_1">Figure 1</xref>')
  end
end
