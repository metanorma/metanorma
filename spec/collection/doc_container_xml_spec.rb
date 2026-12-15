# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Collection do
  def parse_wrapped(xml)
    Nokogiri::XML("<root>#{xml}</root>")
  end

  def collection(flavor = "standoc")
    Class.new(Metanorma::Collection) do
      define_method(:initialize) { |value| @flavor = value }
    end.new(flavor)
  end

  describe "Metanorma::Collection::Document#to_xml" do
    it "returns a metanorma document string in the collection namespace" do
      doc = Metanorma::Collection::Document.parse_file(
        "spec/fixtures/collection/dummy.xml", false, "ISO 12345"
      )
      root = Nokogiri::XML(doc.to_xml).root
      expect(root.name).to eq "metanorma"
      expect(root.namespace.href).to eq "http://metanorma.org"
      expect(root.at_xpath("//*[local-name()='bibdata']")).not_to be_nil
    end

    it "inlines a raw document root" do
      doc = Metanorma::Collection::Document.raw_file(
        "spec/fixtures/collection/dummy.xml",
      )
      root = Nokogiri::XML(doc.to_xml).root
      expect(root.name).to eq "metanorma"
      expect(root.namespace.href)
        .to eq "https://www.metanorma.org/ns/standoc"
      expect(root.at_xpath("//*[local-name()='bibdata']")).not_to be_nil
    end
  end

  describe "Metanorma::Collection#doccontainer1_inner" do
    it "emits the metanorma root with the collection flavor" do
      doc = Metanorma::Collection::Document.parse_file(
        "spec/fixtures/collection/dummy.xml", false, "ISO 12345"
      )
      root = parse_wrapped(collection.doccontainer1_inner(doc)).root
      expect(root.element_children.size).to eq 1
      metanorma = root.element_children.first
      expect(metanorma.name).to eq "metanorma"
      expect(metanorma["flavor"]).to eq "standoc"
      expect(metanorma.at_xpath(".//*[local-name()='bibdata']"))
        .not_to be_nil
    end

    it "emits bibdata and the attachment payload for an attachment" do
      bibitem = Metanorma::Collection::Document.attachment_bibitem("foo.svg")
      doc = Metanorma::Collection::Document.new(
        bibitem,
        "spec/fixtures/collection/pics/action_schemaexpg1.svg",
        attachment: true,
        index: true,
      )
      root = parse_wrapped(collection.doccontainer1_inner(doc)).root
      expect(root.element_children.map(&:name)).to eq %w[bibdata attachment]
      expect(root.at_xpath("./bibdata/docidentifier").text).to eq "foo.svg"
      expect(root.at_xpath("./attachment").text).to start_with "data:"
    end

    it "inlines a raw document root with the collection flavor" do
      doc = Metanorma::Collection::Document.raw_file(
        "spec/fixtures/collection/dummy.xml",
      )
      root = parse_wrapped(collection.doccontainer1_inner(doc)).root
      metanorma = root.element_children.first
      expect(metanorma.name).to eq "metanorma"
      expect(metanorma["flavor"]).to eq "standoc"
      expect(metanorma.at_xpath(".//*[local-name()='bibdata']"))
        .not_to be_nil
    end
  end
end
