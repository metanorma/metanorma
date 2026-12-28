# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Adoc, "tables" do
  let(:table) do
    <<~XML
      <table id="_t1">
        <name>Table 1</name>
        <thead>
          <tr><th>Name</th><th>Value</th></tr>
        </thead>
        <tbody>
          <tr><td>Alpha</td><td>1</td></tr>
          <tr><td colspan="2">Both</td></tr>
        </tbody>
      </table>
    XML
  end

  let(:adoc) { adoc_for(clause_body(table)) }

  it "renders the table anchor, caption and delimiter" do
    expect(adoc).to include("[[_t1]]")
    expect(adoc).to include(".Table 1")
    expect(adoc).to include("|===")
  end

  it "renders the header row as header cells" do
    expect(adoc).to include("h| Name h| Value")
  end

  it "renders content cells" do
    expect(adoc).to include("| Alpha")
    expect(adoc).to include("| 1")
  end

  it "renders cell spans" do
    expect(adoc).to include("2+| Both")
  end

  it "keeps inline formatting inside a cell" do
    xml = <<~XML
      <table id="_t2">
        <tbody><tr><td>See <strong>bold</strong></td></tr></tbody>
      </table>
    XML
    adoc = adoc_for(clause_body(xml))
    expect(adoc).to include("See *bold*")
  end
end
