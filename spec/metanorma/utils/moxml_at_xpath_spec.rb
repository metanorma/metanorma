# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/utils"
require "moxml"

RSpec.describe "Moxml document first-match queries" do
  let(:doc) do
    Moxml.parse(
      "<root xmlns='urn:example'><a id='1'>one</a><a id='2'>two</a></root>",
    )
  end

  it "returns nil for an absent document-wide match" do
    expect(doc.at("//xmlns:missing")).to be_nil
    expect(doc.at("//xmlns:a/xmlns:missing")).to be_nil
  end

  it "returns the first matching element and its attributes" do
    first = doc.at("//xmlns:a")
    expect(first["id"]).to eq("1")
    expect(doc.at("//xmlns:a[@id='2']").text).to eq("two")
  end

  it "returns nil for an absent match below an element" do
    first = doc.at("//xmlns:a")
    expect(first.at(".//xmlns:missing")).to be_nil
    expect(first.at(".//xmlns:a")).to be_nil
  end

  it "returns scalar results" do
    expect(doc.at("count(//xmlns:a)")).to eq(2.0)
  end
end
