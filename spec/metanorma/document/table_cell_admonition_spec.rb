# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe "Table cell admonitions" do
  let(:xml) do
    <<~XML
      <td id="_td1" xmlns="https://www.metanorma.org/ns/standoc">
        <p id="_p1">Description.</p>
        <note id="_n1"><p id="_np1">Note.</p></note>
        <admonition id="_a1" type="caution"><p id="_ap1">Take care.</p></admonition>
      </td>
    XML
  end

  it "parses an admonition inside a text table cell" do
    cell = Metanorma::Document::Components::Tables::TextTableCell.from_xml(xml)

    expect(cell.note.length).to eq(1)
    expect(cell.admonition.length).to eq(1)
    expect(cell.admonition.first.type).to eq("caution")
    expect(cell.admonition.first.paragraphs.first.text.join).to eq("Take care.")
  end

  it "round-trips the cell content in document order" do
    cell = Metanorma::Document::Components::Tables::TextTableCell.from_xml(xml)

    reparsed = Metanorma::Document::Components::Tables::TextTableCell.from_xml(
      cell.to_xml,
    )
    expect(reparsed.note.first.id).to eq("_n1")
    expect(reparsed.admonition.first.id).to eq("_a1")
    expect(reparsed.to_xml.index("<note")).to be <
      reparsed.to_xml.index("<admonition")
  end

  it "declares the admonition attribute on header cells" do
    expect(
      Metanorma::Document::Components::Tables::HeaderTableCell
        .attributes.key?(:admonition),
    ).to be(true)
  end
end
