# frozen_string_literal: true

require_relative "../../../spec_helper"

require "metanorma"
require "metanorma/output"

RSpec.describe Metanorma::Collection::Config::BibdataParser do
  let(:namespaced_xml) do
    <<~XML
      <bibdata xmlns="http://metanorma.org" type="collection">
        <title language="en" type="title-main">Probe Collection</title>
        <docidentifier type="iso" primary="true">ISO 12345</docidentifier>
        <relation type="part-of">
          <bibitem>
            <title language="en" type="title-main">Probe Part</title>
            <docidentifier type="iso">ISO 2</docidentifier>
          </bibitem>
        </relation>
      </bibdata>
    XML
  end

  shared_examples "a bibdata XML reader" do
    it "dispatches a namespaced bibdata to the flavor" do
      expect(described_class.from_xml(namespaced_xml))
        .to be_a(Relaton::Iso::ItemData)
    end

    it "preserves nested relations through namespace stripping" do
      title = described_class.from_xml(namespaced_xml)
        .relation.first.bibitem.title.first.content
      expect(title).to eq("Probe Part")
    end

    it "falls back to the base Relaton item for an unknown flavor" do
      xml = '<bibdata type="collection">' \
            '<docidentifier type="zzz">Z 1</docidentifier></bibdata>'
      expect(described_class.from_xml(xml))
        .to be_instance_of(Relaton::Bib::ItemData)
    end

    it "returns nil for nil input" do
      expect(described_class.from_xml(nil)).to be_nil
    end

    it "returns nil for unparseable input" do
      expect(described_class.from_xml("not xml")).to be_nil
    end

    it "lets caller bugs surface" do
      expect { described_class.from_xml(Object.new) }
        .to raise_error(StandardError)
    end
  end

  describe Metanorma::Collection::Config::BibdataParser do
    it_behaves_like "a bibdata XML reader"

    it "parses a YAML hash through Relaton.parse_bibdata_from_yaml" do
      input = { "docidentifier" => { "type" => "iso", "content" => "ISO 1" },
                "ext" => { "flavor" => "iso" } }
      expect(described_class.from_yaml(input)).to be_a(Relaton::Iso::ItemData)
    end
  end

  describe Metanorma::Presentation::BibdataParser do
    it_behaves_like "a bibdata XML reader"
  end
end
