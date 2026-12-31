require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  # An asset's container is the nearest clause-like ancestor carrying an id.
  # The ancestor walk replaced an axis query that rescanned every descendant
  # of the asset, which dominated the xref pass on table-heavy documents.
  def clause_id_at(xml, id)
    doc = Moxml.parse(xml)
    converter = Metanorma::Presentation::XMLConvert.new(language: "en",
                                                   script: "Latn")
    converter.get_clause_id(doc.at("//*[@id = '#{id}']"))
  end

  it "takes the container from the nearest clause-like ancestor" do
    xml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="outer"><title>Outer</title>
            <clause id="inner"><title>Inner</title>
              <p id="p1">Text</p>
              <note id="n1"><p>Text</p></note>
            </clause>
            <p id="p2">Text</p>
          </clause>
        </sections>
      </iso-standard>
    XML
    expect(clause_id_at(xml, "p1")).to eq "inner"
    expect(clause_id_at(xml, "n1")).to eq "inner"
    expect(clause_id_at(xml, "p2")).to eq "outer"
  end

  it "skips clause-like ancestors that carry no id" do
    xml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="outer"><title>Outer</title>
            <clause><title>Unnumbered</title>
              <p id="p1">Text</p>
            </clause>
          </clause>
        </sections>
      </iso-standard>
    XML
    expect(clause_id_at(xml, "p1")).to eq "outer"
  end

  # The axis query reached a clause-like node through its own children, so
  # the node is its own container.
  it "answers the node's own id for a clause-like node with children" do
    xml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="outer"><title>Outer</title>
            <appendix id="ap1"><title>Appendix</title></appendix>
          </clause>
        </sections>
      </iso-standard>
    XML
    expect(clause_id_at(xml, "ap1")).to eq "ap1"
  end

  it "answers no container outside the clauses" do
    xml = <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <preface><foreword><p id="p1">Text</p></foreword></preface>
      </iso-standard>
    XML
    expect(clause_id_at(xml, "p1")).to be_nil
  end
end
