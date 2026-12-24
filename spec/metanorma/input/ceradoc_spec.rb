# frozen_string_literal: true

require_relative "../../spec_helper"
require "fileutils"
require "nokogiri"

RSpec.describe Metanorma::Input::Ceradoc do
  def xml(source)
    described_class.new.process(source, "document.adoc", :standoc)
  end

  it "serializes the Ceradoc-built document model to semantic XML" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = Nokogiri::XML(xml(source)).remove_namespaces!

    expect(out.root.name).to eq("metanorma")
    expect(out.at_xpath("//bibdata/title").text).to eq("Example")
    expect(out.at_xpath("//sections/clause/title").text).to eq("Scope")
    expect(out.at_xpath("//p/strong").text).to eq("world")
  end

  it "uses the flavor model root when the flavor is registered" do
    expect(Metanorma::Ceradoc.root_class_for(:standoc))
      .to eq(Metanorma::Standoc::Document::Root)
  end
end
