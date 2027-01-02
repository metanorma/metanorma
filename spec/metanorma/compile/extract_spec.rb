# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/compile/extract"

RSpec.describe Metanorma::Compile::Extract do
  it "extracts from a Moxml document without re-parsing XML text" do
    xml = '<metanorma xmlns="urn:test"><sections>' \
          '<sourcecode filename="a.txt">hello</sourcecode>' \
          "</sections></metanorma>"
    document = Moxml.parse(xml)
    dir = Dir.mktmpdir("mn-extract")
    begin
      described_class.extract(document, dir, [:sourcecode])

      expect(File.read(File.join(dir, "sourcecode", "a.txt"))).to eq("hello")
    ensure
      FileUtils.remove_entry(dir)
    end
  end
end
