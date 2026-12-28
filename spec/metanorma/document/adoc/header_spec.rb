# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "document header" do
  let(:bibdata) do
    <<~XML
      <bibdata type="standard">
        <title language="en" type="main">Test standard</title>
        <docidentifier type="ISO">ISO 123</docidentifier>
        <docnumber>ISO 123</docnumber>
        <edition language="en">2</edition>
        <contributor>
          <role type="author"/>
          <person>
            <name><forename>Alice</forename><surname>Smith</surname></name>
          </person>
        </contributor>
        <contributor>
          <role type="publisher"/>
          <organization><name>Standards Body</name></organization>
        </contributor>
        <language>en</language>
        <script>Latn</script>
        <date type="updated"><on>2024-05-01</on></date>
        <status><stage>published</stage></status>
        <copyright><from>2024</from></copyright>
        <keyword>cryptography</keyword>
        <keyword>standards</keyword>
      </bibdata>
    XML
  end

  let(:adoc) do
    adoc_for(clause_body("<p>Body text.</p>"), bibdata: bibdata)
  end

  it "starts with the document title" do
    expect(adoc).to start_with("= Test standard\n")
  end

  it "emits the bibdata fields as document attributes" do
    expect(adoc).to include(":doctype: standard")
    expect(adoc).to include(":docnumber: ISO 123")
    expect(adoc).to include(":edition: 2")
    expect(adoc).to include(":language: en")
    expect(adoc).to include(":script: Latn")
    expect(adoc).to include(":revdate: 2024-05-01")
    expect(adoc).to include(":copyright-year: 2024")
    expect(adoc).to include(":status: published")
    expect(adoc).to include(":authors: Alice Smith")
    expect(adoc).to include(":organization: Standards Body")
    expect(adoc).to include(":keywords: cryptography, standards")
  end

  it "puts the attributes between the title and the body" do
    expect(adoc.index(":doctype: standard"))
      .to be > adoc.index("= Test standard")
    expect(adoc.index(":doctype: standard")).to be < adoc.index("Clause")
  end

  it "asks a flavor hook for extra attributes" do
    hook = ->(_bibdata) { { "docfile" => "test.adoc" } }
    options = { bibdata: bibdata, flavor_attributes: hook }
    adoc = adoc_for(clause_body("<p>Body.</p>"), **options)
    expect(adoc).to include(":docfile: test.adoc")
  end

  it "falls back to the primary docidentifier for the docnumber" do
    bibdata = <<~XML
      <bibdata type="standard">
        <title language="en" type="main">Test standard</title>
        <docidentifier type="ISO" primary="true">ISO 456</docidentifier>
      </bibdata>
    XML
    expect(adoc_for(clause_body("<p>Body.</p>"), bibdata: bibdata))
      .to include(":docnumber: ISO 456")
  end

  it "reads the main title over a variant title" do
    bibdata = <<~XML
      <bibdata type="standard">
        <title language="en" type="variant">Variant</title>
        <title language="en" type="main">Main title</title>
      </bibdata>
    XML
    expect(adoc_for(clause_body("<p>Body.</p>"), bibdata: bibdata))
      .to start_with("= Main title\n")
  end
end
