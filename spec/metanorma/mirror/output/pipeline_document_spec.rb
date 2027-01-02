# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/mirror"

RSpec.describe "Metanorma::Mirror::Output::Pipeline with an in-memory document" do
  let(:pipeline) { Metanorma::Mirror::Output::Pipeline }
  let(:fixture) do
    File.expand_path("../../../fixtures/label_parity/invented.presentation.xml",
                     __dir__)
  end
  let(:xml) { File.read(fixture) }
  let(:model) do
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
  end

  it "produces the same guide as the XML-path pipeline without serializing XML" do
    from_model = pipeline.new(
      document: model,
      xml_path: "invented.presentation.xml",
      flavor: "standoc",
    ).process
    from_xml = pipeline.new(
      xml_path: fixture,
      flavor: "standoc",
    ).process

    expect(from_model.content.to_hash).to eq(from_xml.content.to_hash)
  end
end
