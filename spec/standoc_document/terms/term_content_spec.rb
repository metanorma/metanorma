# frozen_string_literal: true

require "spec_helper"
require "metanorma/document"

RSpec.describe Metanorma::Standoc::Document::Terms::Term do
  it "maps termnote block children and rendering channels" do
    xml = <<~XML
      <term id="_t1">
        <termnote id="_n1" autonum="1">
          <fmt-name><span class="fmt-caption-label">Note 1 to entry</span></fmt-name>
          <fmt-xref-label><span class="fmt-element-name">Note 1</span></fmt-xref-label>
          <p>Note content.</p>
          <ul><li>list item</li></ul>
        </termnote>
      </term>
    XML

    term = described_class.from_xml(xml)
    note = term.note.first

    expect(note).to be_a(Metanorma::Standoc::Document::Terms::TermNote)
    expect(note.id).to eq("_n1")
    expect(note.autonum).to eq("1")
    expect(note.fmt_name)
      .to be_a(Metanorma::Document::Components::Inline::FmtNameElement)
    expect(note.fmt_xref_label.size).to eq(1)
    expect(note.p.first.text).to eq(["Note content."])
    expect(note.ul.size).to eq(1)
  end

  it "maps the formatted term source of presentation XML" do
    xml = <<~XML
      <term id="_t1">
        <source status="identical" type="authoritative" id="_s1">
          <origin bibitemid="ref1" type="inline" citeas="REF 1"/>
        </source>
        <fmt-termsource status="identical" type="authoritative">[SOURCE: <semx element="source" source="_s1"><fmt-xref target="ref1">REF 1, Clause 3.1</fmt-xref></semx>]</fmt-termsource>
      </term>
    XML

    term = described_class.from_xml(xml)

    expect(term.fmt_termsource.size).to eq(1)
    expect(term.fmt_termsource.first)
      .to be_a(Metanorma::Document::Components::Inline::FmtTermsourceElement)
    end

  it "maps the legacy termsource element spelling on a term" do
    xml = <<~XML
      <term id="_t1">
        <termsource status="identical">
          <origin bibitemid="RFC2119" type="inline" citeas="RFC 2119"/>
        </termsource>
      </term>
    XML

    term = described_class.from_xml(xml)

    expect(term.source.size).to eq(1)
    expect(term.source.first)
      .to be_a(Metanorma::Standoc::Document::Terms::TermSource)
    expect(term.source.first.status).to eq("identical")
    expect(term.source.first.origin.bibitemid).to eq("RFC2119")
  end

  it "maps formula, table and figure children of the formatted definition" do
    xml = <<~XML
      <term id="_t1">
        <fmt-definition id="_d1">
          <semx element="definition" source="_def1">
            <p id="_p1">The ratio of widgets to gadgets.</p>
            <formula id="_f1" autonum="1"><fmt-stem type="AsciiMath">w/g</fmt-stem></formula>
            <table id="_tab1"><tbody><tr><td>w</td></tr></tbody></table>
            <figure id="_fig1"><image src="w.png"/></figure>
          </semx>
        </fmt-definition>
      </term>
    XML

    semx = described_class.from_xml(xml).fmt_definition.semx.first

    expect(semx.formula.map(&:id)).to eq(["_f1"])
    expect(semx.table.map(&:id)).to eq(["_tab1"])
    expect(semx.figure.map(&:id)).to eq(["_fig1"])
  end

  it "maps termexample block children" do
    xml = <<~XML
      <term id="_t1">
        <termexample id="_e1">
          <fmt-name><span>EXAMPLE</span></fmt-name>
          <p>Example content.</p>
        </termexample>
      </term>
    XML

    term = described_class.from_xml(xml)
    example = term.example.first

    expect(example).to be_a(Metanorma::Standoc::Document::Terms::TermExample)
    expect(example.p.first.text).to eq(["Example content."])
    expect(example.fmt_name)
      .to be_a(Metanorma::Document::Components::Inline::FmtNameElement)
  end

  it "exposes deprecates designation content and its rendered form" do
    xml = <<~XML
      <term id="_t1">
        <preferred><expression><name>cargo rice</name></expression></preferred>
        <deprecates id="_d1"><expression><name>cargo rice</name></expression></deprecates>
        <fmt-deprecates><p>DEPRECATED: cargo rice</p></fmt-deprecates>
      </term>
    XML

    term = described_class.from_xml(xml)

    expect(term.deprecates.first.expression.name.first.text)
      .to eq(["cargo rice"])
    expect(term.fmt_deprecates.p.first.text).to eq(["DEPRECATED: cargo rice"])
  end

  it "round-trips the presentation name, preferred and admitted channels" do
    xml = <<~XML
      <term id="_t1">
        <fmt-name><span class="fmt-caption-label"><semx element="autonum" source="_t1">3.1</semx><span class="fmt-autonum-delim">.</span></span></fmt-name>
        <fmt-preferred><p><semx element="preferred" source="_p1">cargo rice</semx></p></fmt-preferred>
        <fmt-admitted><p><semx element="admitted" source="_a1">brown rice</semx></p></fmt-admitted>
      </term>
    XML

    term = described_class.from_xml(xml)

    expect(term.fmt_name)
      .to be_a(Metanorma::Document::Components::Inline::FmtNameElement)
    expect(term.fmt_preferred.length).to eq(1)
    expect(term.fmt_admitted.length).to eq(1)

    out = described_class.from_xml(term.to_xml).to_xml
    expect(out).to include("3.1")
    expect(out).to include("cargo rice")
    expect(out).to include("brown rice")
    expect(out).to include("<fmt-name")
  end
end
