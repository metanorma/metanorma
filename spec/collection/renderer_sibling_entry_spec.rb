# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Collection::Renderer do
  let(:renderer) do
    bibdata = "<bibdata><title>Sibling</title></bibdata>"
    files = instance_double(Metanorma::Collection::FileLookup, get: bibdata)
    described_class.allocate.tap { |r| r.instance_variable_set(:@files, files) }
  end

  def replacement_hidden(references_attributes, bibitem_attributes = "")
    xml = Moxml.parse(<<~XML)
      <bibliography><references #{references_attributes}>
        <bibitem id="a" #{bibitem_attributes}/>
      </references></bibliography>
    XML
    renderer.dup_bibitem("ISO 1", xml.at(".//bibitem"))["hidden"]
  end

  it "keeps a listed entry for a sibling listed" do
    expect(replacement_hidden('normative="false"')).to be_nil
  end

  it "keeps an entry of a hidden references section hidden" do
    expect(replacement_hidden('hidden="true"')).to eq("true")
  end

  it "keeps a hidden entry hidden" do
    expect(replacement_hidden('normative="false"', 'hidden="true"'))
      .to eq("true")
  end
end
