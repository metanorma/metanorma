# frozen_string_literal: true

require_relative "../../../spec_helper"

RSpec.describe Metanorma::Document::Builder::Source::Selagraph do
  let(:source) do
    <<~SEL
      meta {
        locale: en
        mn-document-class: generic
        docnumber: 17301
      }

      = Rice

      ~~ Scope
      type: iso-standard.section.scope

      This document specifies rice.
    SEL
  end

  it "is registered for the Selagraph format names" do
    expect(Metanorma::Document::Builder::Source.adapter_for(:selagraph)).to eq(described_class)
    expect(Metanorma::Document::Builder::Source.adapter_for(:sel)).to eq(described_class)
  end

  it "maps document metadata to flat header attributes" do
    core = Metanorma::Document::Builder::Source.parse(source, format: :selagraph)
    expect(core.attributes["mn-document-class"]).to eq("generic")
    expect(core.attributes["locale"]).to eq("en")
    expect(core.attributes["language"]).to eq("en")
    expect(core.attributes["docnumber"]).to eq("17301")
  end

  it "selects a flavor from a Selagraph profile module import" do
    imported = <<~SEL
      use iso-standard

      = Rice

      ~~ Scope
      type: iso-standard.section.scope

      This document specifies rice.
    SEL
    core = Metanorma::Document::Builder::Source::Selagraph.parse(imported)
    expect(core.attributes["mn-document-class"]).to eq("iso")
  end

  it "maps canonical meta, bibdata and document blocks to header attributes" do
    canonical = <<~SEL
      meta {
        locale: "en"
        revdate: 2016-05-01
      }

      bibdata {
        identifier {
          docnumber: 17301
          edition: 2
        }
        docnumber: 17301
        edition: 2
        language: en
        script: latn
        status {
          stage: 30
          substage: 92
        }
        ext {
          doctype: international-standard
          tcDocumentNumber: 3321
        }
      }

      document {
        xrefstyle: short
        sectnumlevels: 7
      }

      = Rice
    SEL
    core = Metanorma::Document::Builder::Source::Selagraph.parse(canonical)
    expect(core.attributes["language"]).to eq("en")
    expect(core.attributes["revdate"]).to eq("2016-05-01")
    expect(core.attributes["docnumber"]).to eq("17301")
    expect(core.attributes["edition"]).to eq("2")
    expect(core.attributes["script"]).to eq("latn")
    expect(core.attributes["docstage"]).to eq("30")
    expect(core.attributes["docsubstage"]).to eq("92")
    expect(core.attributes["doctype"]).to eq("international-standard")
    expect(core.attributes["tc-docnumber"]).to eq("3321")
    expect(core.attributes["xrefstyle"]).to eq("short")
    expect(core.attributes["sectnumlevels"]).to eq("7")
  end

  it "normalises a typed Selagraph section to the CoreModel shape the builder reads" do
    core = Metanorma::Document::Builder::Source.parse(source, format: :selagraph)
    section = core.children.grep(Ceradoc::CoreModel::SectionElement).first
    expect(section.document_profile).to eq("scope")
    expect(section.attributes["type"]).to eq("scope")
    expect(Array(section.element_attributes)).to be_empty
  end

  it "builds a Metanorma document model from a Selagraph source" do
    root = Metanorma::Document::Builder.parse(source, format: :selagraph)
    xml = root.to_xml
    expect(xml).to include('<clause id="', 'type="scope"', "<title>Scope</title>")
    expect(xml).to include("This document specifies rice.")
    expect(xml).to include("<docnumber>17301</docnumber>")
  end

  it "builds typed inline footnote and formula nodes" do
    typed = source.sub(
      "This document specifies rice.",
      "This document specifies rice{ type: footnote | A footnote. }. " \
      "Let { type: math.formula, surface: asciimath | t_90 } be the time.",
    )
    root = Metanorma::Document::Builder.parse(typed, format: :selagraph)
    xml = root.to_xml
    expect(xml).to include("<fn ")
    expect(xml).to include("A footnote.")
    expect(xml).to include("<stem ")
    expect(xml).to include("<asciimath>t_90</asciimath>")
  end

  it "lowers Selagraph typed blocks to the builder block classes" do
    typed = <<~SEL
      meta {
        mn-document-class: generic
        language: en
      }

      = Rice

      ~~ Scope
      type: iso-standard.section.scope

      {
      type: admonition
      kind: note

      This note has *emphasis*.
      }

      {
      type: math.formula
      surface: asciimath

      t_90 = (0.5 (x - mu)^2) / sigma
      }

      {
      type: code
      surface: ruby
      title: Sample code

      puts "Hello, world."
      }

      {
      type: table
      title: Measured values
      header-rows: 1

      | Sample | Moisture |
      | A | 14.2 % |
      }

      {
      type: definition
      term: moisture
      definition: mass fraction of water in the sample
      }

      {
      type: quote
      author: ISO
      source: "#iso712"
      locality: "section 1"

      This International Standard gives the minimum specifications for rice.
      }

      {
      type: figure
      id: figure1
      title: Sample image

      {
      type: image
      path: "rice_images/rice_image1.png"
      alt: A sample image
      }
      }
    SEL
    root = Metanorma::Document::Builder.parse(typed, format: :selagraph)
    xml = root.to_xml
    expect(xml).to include("<note ")
    expect(xml).to include("This note has <strong>emphasis</strong>.")
    expect(xml).to include("<formula ")
    expect(xml).to include("<sourcecode ")
    expect(xml).to include("<table ")
    expect(xml).to include("<dl ")
    expect(xml).to include("<quote ")
    expect(xml).to include('bibitemid="iso712"')
    expect(xml).to include("<figure ")
    expect(xml).to include("rice_images/rice_image1.png")
  end

  it "lowers model-fill typed blocks: change annotations, bibliography, concepts and addresses" do
    typed = <<~SEL
      meta {
        mn-document-class: generic
        language: en
      }

      = Model fill-ins

      ~~ Scope
      type: iso-standard.section.scope

      {
      type: annotation.change
      kind: comment
      by: ISO
      date: 2017-01-01
      visibility: "[author, editor]"

      A change annotation.
      }

      {
      type: relaton.bibliographic-item
      id: iso712
      identifier { docnumber: 712, edition: 2009 }
      title: Cereals and cereal products — Determination of moisture content
      }

      {
      type: glossarist.concept
      id: paddy
      designations { type: glossarist.expression-designation, text: paddy, language: eng, normativeStatus: preferred }
      designations { type: glossarist.expression-designation, text: paddy rice, language: eng, normativeStatus: admitted }
      definition { content: rice retaining its husk after threshing }
      notes { content: A note about paddy. }
      }

      {
      type: address
      name: Vache Equipment
      street: Fictitious
      country: World
      email: gehf@vacheequipment.fic
      }
    SEL
    root = Metanorma::Document::Builder.parse(typed, format: :selagraph)
    xml = root.to_xml
    expect(xml).to include("<annotation ")
    expect(xml).to include('reviewer="ISO"')
    expect(xml).to include("A change annotation.")
    expect(xml).to include("anchor=\"iso712\"")
    expect(xml).to include("Cereals and cereal products")
    expect(xml).to include("<dt>paddy</dt>")
    expect(xml).to include("<dt>paddy rice</dt>")
    expect(xml).to include("Note: A note about paddy.")
    expect(xml).to include("Vache Equipment, Fictitious, World, gehf@vacheequipment.fic")
  end
end
