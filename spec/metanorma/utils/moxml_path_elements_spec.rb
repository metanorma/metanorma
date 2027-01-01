# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/utils"
require "moxml"

RSpec.describe "Moxml node paths" do
  let(:doc) do
    Moxml.new(:leptris).parse(
      "<root><a><b>x</b><b>y</b></a><a/><a><b>z</b></a></root>",
    )
  end

  it "indexes only same-name element siblings" do
    first_a = doc.root.elements.first
    expect(first_a.path).to eq("/root/a[1]")
    expect(first_a.elements.first.path).to eq("/root/a[1]/b[1]")
    expect(first_a.elements.to_a.last.path).to eq("/root/a[1]/b[2]")
    expect(doc.root.elements.to_a.last.elements.first.path)
      .to eq("/root/a[3]/b")
    expect(doc.root.path).to eq("/root")
    expect(doc.path).to eq("/")
  end

  it "follows an element as it is detached and re-attached" do
    b = doc.root.elements.first.elements.first
    b.remove
    expect(b.path).to eq("/b")
    doc.root.elements.to_a.last.add_child(b)
    expect(b.path).to eq("/root/a[3]/b[2]")
  end
end
