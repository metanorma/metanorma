require "spec_helper"

# Keep the presentation_xml_* filename convention used by this repository.
RSpec.describe IsoDoc::PresentationXMLConvert do # rubocop:disable RSpec/SpecFilePathFormat
  let(:converter) { described_class.new(presxml_options) }
  let(:input) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
          <clause id="scope" type="scope"><title>Scope</title>
            <p><span class="modified modified-editorial">Changed <em>wording</em>.</span></p>
            <p><span class="modified">Another change.</span></p>
          </clause>
          <clause id="requirements"><title>Requirements</title>
            <p><span class="custom modified modified-Technical">Changed requirement.</span></p>
            <clause id="details"><title>Details</title>
              <p><span class="modified modified-addition">Added detail.</span></p>
            </clause>
          </clause>
        </sections>
        <annex id="annex" obligation="informative"><title>Examples</title>
          <p><span class="modified modified-deletion">Removed example.</span></p>
          <clause id="annex-detail"><title>Detail</title>
            <p><span class="modified">Annex detail.</span></p>
          </clause>
        </annex>
      </iso-standard>
    XML
  end
  let(:xml) do
    Nokogiri::XML(converter.convert("test", input, true))
  end

  let(:expected_passages) do
    [
      { clause_id: "scope", clause_label: "1", kind: "editorial",
        text: "Changed wording." },
      { clause_id: "scope", clause_label: "1", kind: nil,
        text: "Another change." },
      { clause_id: "requirements", clause_label: "2", kind: "Technical",
        text: "Changed requirement." },
      { clause_id: "details", clause_label: "2.1", kind: "addition",
        text: "Added detail." },
      { clause_id: "annex", clause_label: "Annex A(informative)",
        kind: "deletion", text: "Removed example." },
      { clause_id: "annex-detail", clause_label: "A.1", kind: nil,
        text: "Annex detail." },
    ]
  end

  it "lists passages in two clauses and an annex in document order" do
    passages = converter.modified_passages(xml).map do |passage|
      passage.merge(clause_label:
        Nokogiri::XML.fragment(passage[:clause_label]).text)
    end
    expect(passages).to eq(expected_passages)
  end

  it "returns the computed xref label including its markup" do
    xml
    converter.xrefs.get["scope"][:label] = "<strong>Custom label</strong>"
    expect(converter.modified_passages(xml).first[:clause_label])
      .to eq("<strong>Custom label</strong>")
  end

  it "does not reparse the xrefs" do
    xml
    allow(converter.xrefs).to receive(:parse).and_call_original
    converter.modified_passages(xml)
    expect(converter.xrefs).not_to have_received(:parse)
  end

  it "does not change the document" do
    before = xml.to_xml
    converter.modified_passages(xml)
    expect(xml.to_xml).to eq(before)
  end

  it "returns an empty list when no passage is marked" do
    xml.xpath("//xmlns:span").each { |span| span.delete("class") }
    expect(converter.modified_passages(xml)).to eq([])
  end

  it "keeps passages without an enclosing clause" do
    xml.root.add_child('<p><span class="modified">Outside a clause.</span></p>')
    expect(converter.modified_passages(xml).last).to eq(
      clause_id: nil, clause_label: nil, kind: nil, text: "Outside a clause.",
    )
  end
end
