require "spec_helper"

RSpec.describe IsoDoc do
  let(:input) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata><language>en</language></bibdata>
        <preface><foreword id="fwd"><p id="p1"><eref bibitemid="ISO712"/></p></foreword></preface>
        <bibliography><references id="refs" obligation="informative" normative="false">
          <title>Bibliography</title>
          <bibitem id="ISO712" type="standard">
            <title type="main">Cereals or cereal products</title>
            <docidentifier type="ISO" primary="true">ISO 712:2009</docidentifier>
            <contributor><role type="publisher"/><organization><name>ISO</name><abbreviation>ISO</abbreviation></organization></contributor>
            <note type="Unpublished-Status"><p>Cancelled and replaced by ISO 712-1:2024.</p></note>
          </bibitem>
        </references></bibliography>
      </iso-standard>
    XML
  end

  def converted(options)
    IsoDoc::PresentationXMLConvert.new(presxml_options.merge(options))
      .convert("test", input, true)
  end

  it "renders the status note as a footnote by default",
     :aggregate_failures do
    out = converted({})
    expect(out).to include(
      "Cancelled and replaced by ISO 712-1:2024.",
    )
    expect(out).to match(
      %r{<fn [^>]*>.*Cancelled and replaced by ISO 712-1:2024\.},
    )
  end

  it "suppresses the status footnote when biblio-status-notes is false",
     :aggregate_failures do
    out = converted(bibliostatusnotes: false)
    expect(out).not_to include("Cancelled and replaced by ISO 712-1:2024.")
    expect(out).not_to include("Unpublished-Status")
    expect(out).not_to include("<fn")
  end

  it "treats the string false value as suppression" do
    out = converted(bibliostatusnotes: "false")
    expect(out).not_to include("Cancelled and replaced by ISO 712-1:2024.")
  end
end
