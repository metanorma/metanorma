# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation do
  let(:input) { <<~INPUT }
    <iso-standard xmlns="http://riboseinc.com/isoxml">
      <bibdata><language>en</language></bibdata>
      <preface><foreword id="_f"><p id="_p">Text</p></foreword></preface>
      <bibliography><references id="_refs" obligation="informative" normative="false">
        <title>Bibliography</title>
        <bibitem id="A" type="standard">
          <formattedref>A fake title. PDF Association, 2026.</formattedref>
          <docidentifier type="metanorma">[1]</docidentifier>
          <note type="display,editorial"><p>This entry may be revised later.</p></note>
        </bibitem>
        <bibitem id="B" type="standard">
          <formattedref>Second title. PDF Association, 2026.</formattedref>
          <docidentifier type="metanorma">[2]</docidentifier>
          <note type="display,warning"><p>Careful.</p></note>
        </bibitem>
        <bibitem id="C" type="standard">
          <formattedref>Third title. PDF Association, 2026.</formattedref>
          <docidentifier type="metanorma">[3]</docidentifier>
          <note type="display"><p>Plain display note.</p></note>
        </bibitem>
      </references></bibliography>
    </iso-standard>
  INPUT

  def presentation_xml(input)
    output = Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    doc = moxml_tree(output)
    doc.remove_namespaces!
    doc
  end

  def display_note_verdict
    doc = presentation_xml(input)
    [["A", "admonition[@type = 'editorial']"],
     ["B", "admonition[@type = 'warning']"],
     ["C", "note[@type = 'display']"]].map do |id, elem|
      doc.at("//bibitem[@id = '#{id}']/formattedref/#{elem}//p").text
    end
  end

  it "renders display notes with admonition types as admonitions" do
    expect(display_note_verdict).to eq([
      "This entry may be revised later.",
      "Careful.",
      "Plain display note.",
    ])
  end
end
