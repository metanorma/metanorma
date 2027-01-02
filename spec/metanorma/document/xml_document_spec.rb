# frozen_string_literal: true

require_relative "../../spec_helper"
require "leptris"
require "metanorma/document/xml_document"

RSpec.describe Metanorma::Document::XMLDocument do
  let(:native) { Leptris::XML.parse('<a><b x="1">t</b></a>') }

  it "wraps a native document so the Moxml mutation faces work" do
    wrapped = described_class.wrap(native)

    expect(wrapped).to be_a(Moxml::Wrappers::Document)
    wrapped.root["y"] = "2"
    wrapped.root.children.first.text = "new"

    expect(wrapped.to_xml).to include('y="2"')
    expect(wrapped.to_xml).to include('<b x="1">new</b>')
  end
end
