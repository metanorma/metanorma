# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Document::Blocks::Form do
  let(:xml) do
    <<~XML
      <form id="f1" name="signup" action="/submit">
        <label for="n1">Name</label>
        <input id="n1" type="text" name="who" value="Ann" maxlength="20" minlength="2" disabled="true" readonly="true"/>
        <input id="c1" type="checkbox" name="agree" checked="true"/>
      </form>
    XML
  end
  let(:form) { described_class.from_xml(xml) }
  let(:text_input) { form.input.first }

  it "keeps the target of a label" do
    expect(form.label.first.for_attr).to eq("n1")
  end

  it "keeps the type of an input" do
    expect(text_input.type).to eq("text")
  end

  it "keeps the length limits of an input" do
    expect([text_input.maxlength, text_input.minlength]).to eq([20, 2])
  end

  it "keeps the disabled and readonly flags of an input" do
    expect([text_input.disabled, text_input.readonly]).to eq([true, true])
  end

  it "keeps the checked flag of an input" do
    expect(form.input.last.checked).to be(true)
  end

  it "writes the new attributes back out" do
    expect(form.to_xml).to include('type="text"', 'for="n1"', 'maxlength="20"')
  end
end
