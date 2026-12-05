# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Standoc::Block do
  let(:harness) { Object.new.extend(described_class) }

  def cleaned(xml)
    doc = Nokogiri::XML(xml)
    harness.key_cleanup(doc)
    doc
  end

  it "wraps a keyed element in a key node" do
    doc = cleaned("<root><clause key='true' id='a'><p>Text</p></clause></root>")

    expect(doc.at("//key/clause")["id"]).to eq("a")
    expect(doc.at("//key/clause/p").text).to eq("Text")
    expect(doc.at("//clause")["key"]).to be_nil
  end

  it "wraps a keyed element nested inside another, leaving no key attribute" do
    doc = cleaned(<<~XML)
      <root><clause key="true" id="outer"><p>Outer</p>
      <clause key="true" id="inner"><p>Inner</p></clause></clause></root>
    XML

    expect(doc.xpath("//key").size).to eq(1)
    expect(doc.at("//key/clause[@id='outer']")).not_to be_nil
    expect(doc.at("//key/clause[@id='outer']//clause[@id='inner']"))
      .not_to be_nil
    expect(doc.xpath("//*[@key]")).to be_empty
  end

  it "concatenates adjacent key nodes" do
    doc = cleaned(<<~XML)
      <root><clause key="true" id="a"><p>One</p></clause>
      <clause key="true" id="b"><p>Two</p></clause></root>
    XML

    expect(doc.xpath("//key").size).to eq(1)
    expect(doc.xpath("//key/clause").map { |c| c["id"] }).to eq %w(a b)
  end

  it "unwraps a key nested inside a key" do
    doc = cleaned("<root><key><clause><key><p>Text</p></key></clause></key></root>")

    expect(doc.at("//key/clause/p")).not_to be_nil
    expect(doc.at("//key//key")).to be_nil
  end
end
