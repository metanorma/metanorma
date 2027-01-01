# frozen_string_literal: true

require "spec_helper"

RSpec.describe "presentation XML bulletless lists" do
  def list_xml(input)
    pres = Metanorma::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
    moxml_tree(pres)
  end

  let(:semantic) do
    <<~XML
      <iso-standard xmlns="http://riboseinc.com/isoxml">
      <preface>
      <foreword id="F" displayorder="1">
      <ul id="U1" type="nobullet">
      <li id="U1L1"><p id="P1">No bullets</p></li>
      </ul>
      <ul id="U2" type="no-bullet">
      <li id="U2L1"><p id="P2">Also no bullets</p></li>
      </ul>
      <ol id="O1" type="nobullet">
      <li id="O1L1"><p id="P3">No numbers</p></li>
      </ol>
      <ol id="O2" type="none">
      <li id="O2L1"><p id="P4">None style</p></li>
      </ol>
      <ul id="U3">
      <li id="U3L1"><p id="P5">Bullets</p></li>
      </ul>
      </foreword></preface>
      </iso-standard>
    XML
  end

  it "leaves bulletless unordered and ordered list items without a label" do
    doc = list_xml(semantic)

    %w(U1 U2 O1 O2).each do |id|
      list = doc.at("//*[@id='#{id}']")
      expect(list["type"]).not_to be_nil
      fmt = list.at("./*[local-name()='li']/*[local-name()='fmt-name']")
      expect(fmt).not_to be_nil
      expect(fmt.text.strip).to eq("")
    end
  end

  it "keeps the bullet marker on an ordinary unordered list" do
    doc = list_xml(semantic)
    ul = doc.at("//*[@id='U3']")
    fmt = ul.at("./*[local-name()='li']/*[local-name()='fmt-name']")

    expect(fmt.text.strip).not_to be_empty
  end
end
