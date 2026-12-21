# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::TableTransformer do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :table_cell_inline_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:td) do
    "<td>Ask the <concept id=\"c1\"><refterm>auditor</refterm>" \
      "<renderterm>auditor</renderterm></concept><fmt-concept><semx " \
      "element=\"concept\" source=\"c1\"><em>auditor</em></semx></fmt-concept> " \
      "about <image src=\"images/a.png\" mimetype=\"image/png\"/><index>" \
      "<primary>audit</primary></index> here</td>"
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Cell images</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title>
            <table id="table1"><tbody><tr>#{td}</tr></tbody></table>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }
  let(:cell) { sts_xml[%r{<td\b.*?</td>}m] }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  it "emits the image as an inline graphic between the words around it" do
    expect(cell).to match(%r{about\s*<inline-graphic[^>]*href="a"[^>]*/>\s*here})
  end

  it "prints the concept once and no index term" do
    expect(cell.scan("auditor").size).to eq(1)
    expect(cell).not_to include(">audit<", " audit ")
  end

  context "with deleted words" do
    let(:td) { "<td>It must be <del>dirty </del>clean</td>" }

    it "leaves them out" do
      expect(cell).to eq("<td>It must be clean</td>")
    end
  end

  context "with inserted words" do
    let(:td) { "<td>It must be <add>very </add>clean</td>" }

    it "keeps them with the space after them" do
      expect(cell).to eq("<td>It must be very clean</td>")
    end
  end
end
