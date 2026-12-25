# frozen_string_literal: true

require_relative "../../spec_helper"
require "nokogiri"

RSpec.describe Metanorma::Ceradoc::SemanticLayout do
  let(:converter) { Metanorma::Standoc::Converter.new(:standoc, {}) }

  # The layout runs on the serialization after the front end's line breaks
  # are inserted, as in the SemanticXml pipeline.
  def layout(xml)
    doc = Nokogiri::XML(converter.insert_xml_cr(xml.dup))
    described_class.new(converter).layout(doc)
    doc
  end

  def gaps(node)
    node.children.map { |c| c.text? ? c.content : "<#{c.name}>" }
  end

  it "joins consecutive blocks of a container with the front end's breaks" do
    doc = layout(<<~XML)
      <metanorma type="semantic"><sections><clause><title>T</title><p>a</p><p>b</p></clause></sections></metanorma>
    XML
    expect(gaps(doc.at("//clause"))).to eq(
      ["\n", "<title>", "\n", "<p>", "\n\n", "<p>", "\n"],
    )
  end

  it "gives the document root its leading, trailing and front-matter breaks" do
    doc = layout("<metanorma type=\"semantic\"><bibdata/><sections/></metanorma>")
    expect(gaps(doc.root)).to eq(["\n", "<bibdata>", "\n", "<sections>", "\n"])
  end

  it "lays out designations, definition and source of a term" do
    doc = layout(<<~XML)
      <metanorma><sections><clause><term><preferred><expression><name>a</name></expression></preferred><admitted><expression><name>b</name></expression></admitted><definition><verbal-definition><p>x</p></verbal-definition></definition><source status="modified"><origin>x</origin><modification><p>y</p></modification></source></term></clause></sections></metanorma>
    XML
    expect(gaps(doc.at("//term"))).to eq(
      ["<preferred>", "<admitted>", "\n\n\n\n", "<definition>", "\n\n\n ", "<source>"],
    )
    expect(gaps(doc.at("//verbal-definition"))).to eq(["<p>"])
  end

  it "keeps the whitespace runs the moved sections elements leave behind" do
    doc = layout(<<~XML)
      <metanorma><preface><foreword><title>Foreword</title><p>x</p></foreword><introduction><title>Introduction</title><p>y</p></introduction></preface><sections><clause type="scope"><title>Scope</title><p>z</p></clause><clause><title>Body</title><p>w</p></clause></sections><annex><title>A</title><p>q</p></annex><bibliography><references normative="true"><title>Normative references</title></references><references normative="false"><title>Bibliography</title></references></bibliography></metanorma>
    XML
    runs = gaps(doc.at("//sections"))
    expect(runs).to eq(["\n\n", "<clause>", "\n\n\n\n", "<clause>", "\n\n\n\n\n"])
    expect(gaps(doc.at("//bibliography"))).to eq(["<references>", "<references>"])
  end

  it "indents fetched bibliography items the way the bibliography renderer does" do
    doc = Nokogiri::XML(<<~XML)
      <metanorma><bibliography><references><bibitem id="x" schema-version="v1.5.6"><fetched>2020-01-01</fetched><title language="en">T</title><date type="published"><on>2020-01-01</on></date></bibitem></references></bibliography></metanorma>
    XML
    described_class.new(converter).indent_bibliography(doc)
    expect(gaps(doc.at("//bibitem"))).to eq(
      ["\n  ", "<fetched>", "\n  ", "<title>", "\n  ", "<date>", "\n"],
    )
    expect(gaps(doc.at("//date"))).to eq(["\n    ", "<on>", "\n  "])
  end
end
