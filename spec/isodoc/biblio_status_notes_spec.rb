require "spec_helper"

RSpec.describe Metanorma::Presentation do
  let(:input) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>en</language></bibdata>
        <preface><foreword id="fwd"><p id="p1"><eref bibitemid="ISO712"/><eref bibitemid="ISO713"/></p></foreword></preface>
        <bibliography><references id="refs" obligation="informative" normative="false">
          <title>Bibliography</title>
          <bibitem id="ISO712" type="standard">
            <title type="main">Cereals or cereal products</title>
            <docidentifier type="ISO" primary="true">ISO 712:2009</docidentifier>
            <contributor><role type="publisher"/><organization><name>ISO</name><abbreviation>ISO</abbreviation></organization></contributor>
            <note type="Unpublished-Status"><p>Cancelled and replaced by ISO 712-1:2024.</p></note>
          </bibitem>
          <bibitem id="ISO713" type="standard" suppress_status_note="true">
            <title type="main">Cereals or cereal products — Determination of moisture content</title>
            <docidentifier type="ISO" primary="true">ISO 713:2009</docidentifier>
            <contributor><role type="publisher"/><organization><name>ISO</name><abbreviation>ISO</abbreviation></organization></contributor>
            <note type="Unpublished-Status"><p>Withdrawn.</p></note>
          </bibitem>
        </references></bibliography>
      </iso-standard>
    XML
  end

  let(:output) do
    Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
  end

  it "removes the status footnote only on the flagged reference",
     :aggregate_failures do
    expect(output).to include("Cancelled and replaced by ISO 712-1:2024.")
    expect(output).to match(
      %r{<fn [^>]*>.*Cancelled and replaced by ISO 712-1:2024\.},
    )
    expect(output).not_to include("Withdrawn.")
    expect(output.scan("Unpublished-Status").size).to eq 1
    expect(output.scan(/<fn [^>]*>/).size).to eq 1
  end

  it "keeps the status footnote when the flag is absent",
     :aggregate_failures do
    unflagged = input.sub(' suppress_status_note="true"', "")
    out = Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", unflagged, true)
    expect(out).to include("Withdrawn.")
    expect(out).to match(%r{<fn [^>]*>.*Withdrawn\.})
    expect(out.scan(/<fn [^>]*>/).size).to eq 2
  end
end
