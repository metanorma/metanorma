# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Input::Document do
  def process(source)
    described_class.new.process(source, "document.adoc", :standoc)
  end

  it "serializes the built document model" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = process(source)

    expect(out).to include("<bibdata")
    expect(out).to include(">Example</title>")
    expect(out).to include(">Scope</title>")
    expect(out).to include("<strong>world</strong>")
  end

  it "serializes without inserting formatting whitespace between elements" do
    source = "= Example\n\n== Scope\n\nHello *world*.\n"
    out = process(source)

    expect(out.lines.size).to eq(2)
  end

  it "uses the flavor model root when the flavor is registered" do
    expect(Metanorma::Document::Builder.root_class_for(:standoc))
      .to eq(Metanorma::Standoc::Document::Root)
  end
end
