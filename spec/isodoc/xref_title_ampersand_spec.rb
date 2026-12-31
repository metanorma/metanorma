# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  def xrefs(xml)
    Moxml.parse(described_class.new({}).convert("test", xml, true))
      .xpath("//*[local-name() = 'fmt-xref']").map(&:text)
  end

  it "refers to clauses whose titles hold an ampersand" do
    expect(xrefs(<<~XML)).to eq ["Clause 1.1", "Research & Development", "Annex A"]
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <preface><foreword id="f" displayorder="1"><title>Research &amp; Development</title>
          <p><xref target="b"/> <xref target="f"/> <xref target="x"/></p></foreword></preface>
        <sections><clause id="a"><title>Q&amp;A</title>
          <clause id="b"><title>Collection &amp; Ingest</title></clause></clause></sections>
        <annex id="x"><title>Bits &amp; pieces</title></annex>
      </metanorma>
    XML
  end
end
