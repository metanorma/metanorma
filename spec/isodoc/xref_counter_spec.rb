# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation::XrefGen::Counter do
  def list_node(type = nil)
    attr = type ? %( type="#{type}") : ""
    Moxml::DocumentFragment.parse("<ol id='l'#{attr}><li>x</li></ol>").at("//ol")
  end

  it "produces valid UTF-8 alphabet labels past z" do
    label = described_class.new(32).listlabel(list_node, 1)
    expect(label).to eq((96 + 32).chr(Encoding::UTF_8))
    expect(label.encoding).to eq(Encoding::UTF_8)
    expect(label.valid_encoding?).to be(true)
  end

  it "keeps labels a-z unchanged" do
    expect(described_class.new(1).listlabel(list_node, 1)).to eq("a")
    expect(described_class.new(26).listlabel(list_node, 1)).to eq("z")
  end
end
