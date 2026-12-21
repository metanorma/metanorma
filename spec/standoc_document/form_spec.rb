# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe "form element mapping" do
  let(:form) do
    Metanorma::Standoc::Document::Blocks::Form.from_xml(<<~XML)
      <form id="F0" name="F1" action="/a">
        <label for="cars">Select a <em>new</em> car:</label>
        <select id="cars" name="cars" value="fiat">
          <option value="volvo">Volvo</option>
          <option value="fiat">Fiat</option>
        </select>
        <textarea id="t1" name="message" rows="10" cols="30" value="Hi"/>
      </form>
    XML
  end

  it "keeps the text of a label" do
    label = form.label.first
    expect(label.for_attr).to eq("cars")
    expect(label.to_xml).to include("Select a", "<em>new</em>", "car:")
  end

  it "parses a select with its options" do
    select = form.select.first
    expect([select.id, select.name, select.value]).to eq(%w[cars cars fiat])
    expect(select.option.map(&:content)).to eq(%w[Volvo Fiat])
  end

  it "parses a textarea" do
    textarea = form.textarea.first
    expect([textarea.id, textarea.name, textarea.rows, textarea.cols])
      .to eq(["t1", "message", 10, 30])
  end

  it "keeps the document order of controls" do
    names = form.element_order.reject(&:text?).map(&:name)
    expect(names).to eq(%w[label select textarea])
  end
end
