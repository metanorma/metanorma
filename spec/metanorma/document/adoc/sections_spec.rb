# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "sections" do
  let(:document_xml) do
    <<~XML
      <preface>
        <foreword><title>Foreword</title><p>Foreword text.</p></foreword>
        <abstract><title>Abstract</title><p>Abstract text.</p></abstract>
        <introduction><title>Introduction</title>
          <p>Introduction text.</p></introduction>
        <acknowledgements><title>Acknowledgements</title>
          <p>Thanks.</p></acknowledgements>
      </preface>
      <sections>
        <clause id="_scope" obligation="normative"><title>Scope</title>
          <p>Scope text.</p>
          <clause id="_sub"><title>Sub clause</title><p>Sub text.</p></clause>
        </clause>
      </sections>
      <annex id="_annex" obligation="informative"><title>Annex A</title>
        <p>Annex text.</p>
      </annex>
    XML
  end

  let(:adoc) { adoc_for(document_xml) }

  it "renders every preface section as a first-level heading" do
    expect(adoc).to include("== Foreword")
    expect(adoc).to include("== Abstract")
    expect(adoc).to include("== Introduction")
    expect(adoc).to include("== Acknowledgements")
  end

  it "renders preface section text" do
    expect(adoc).to include("Foreword text.")
    expect(adoc).to include("Abstract text.")
    expect(adoc).to include("Introduction text.")
    expect(adoc).to include("Thanks.")
  end

  it "renders clauses with their anchors" do
    expect(adoc).to include("[[_scope]]\n== Scope")
    expect(adoc).to include("[[_sub]]\n=== Sub clause")
    expect(adoc).to include("Scope text.")
    expect(adoc).to include("Sub text.")
  end

  it "marks an annex as an appendix" do
    expect(adoc).to include("[[_annex]]\n[appendix]\n== Annex A")
    expect(adoc).to include("Annex text.")
  end

  it "keeps the preface before the body and the body before the annex" do
    expect(adoc.index("== Foreword")).to be < adoc.index("== Scope")
    expect(adoc.index("== Scope")).to be < adoc.index("== Annex A")
  end

  it "renders clauses held in a sections container subclass" do
    subclass = Class.new(Metanorma::Standoc::Document::Sections::Sections)
    doc = adoc_root(clause_body("<p>Scope text.</p>", id: "_scope",
                                title: "Scope"))
    container = doc.sections
    custom = subclass.new
    custom.clause = container.clause
    doc.sections = custom
    adoc = Metanorma::Document::Adoc.to_adoc(doc)
    expect(adoc).to include("[[_scope]]\n== Scope")
    expect(adoc).to include("Scope text.")
  end

  it "renders a terms section and its terminology entries" do
    body = <<~XML
      <sections>
        <terms id="_terms">
          <title>Terms and definitions</title>
          <p>For the purposes of this document, the following apply.</p>
          <term id="term-alpha">
            <preferred><expression><name>alpha</name></expression></preferred>
            <definition>
              <verbal-definition><p>The first letter.</p></verbal-definition>
            </definition>
          </term>
        </terms>
      </sections>
    XML
    adoc = adoc_for(body)
    expect(adoc).to include("[[_terms]]\n== Terms and definitions")
    expect(adoc).to include("For the purposes of this document")
    expect(adoc).to include("alpha::")
    expect(adoc).to include("The first letter.")
  end
end
