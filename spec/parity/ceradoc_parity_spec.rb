# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../../script/ceradoc_parity"

RSpec.describe CeradocParity do
  def declared_flavor(source)
    Dir.mktmpdir("parity-flavor") do |dir|
      path = File.join(dir, "document.adoc")
      File.write(path, source)
      described_class.declared_flavor(path)
    end
  end

  it "reads the declared document class from the header" do
    expect(declared_flavor(<<~ADOC)).to eq("iso")
      = Title
      :mn-document-class: iso

      Body.
    ADOC
  end

  it "reads a bare document-class header" do
    expect(declared_flavor(<<~ADOC)).to eq("iec")
      = Title
      :document-class: iec

      Body.
    ADOC
  end

  it "returns nil when the header declares no flavor" do
    expect(declared_flavor(<<~ADOC)).to be_nil
      = Title
      :language: en

      Body.
    ADOC
  end
end
