# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/presentation/document_handoff"

RSpec.describe Metanorma::Presentation::DocumentHandoff do
  let(:path) do
    File.join(Dir.tmpdir, "metanorma-handoff-test.presentation.xml")
  end

  after do
    described_class.delete(path)
  end

  it "hands a document over once and consumes it on take" do
    document = "presentation-document"
    described_class.store(path, document)

    expect(described_class.take(path)).to equal(document)
    expect(described_class.take(path)).to be_nil
  end

  it "normalizes relative and absolute path spellings to one key" do
    relative = "metanorma-handoff-relative.presentation.xml"
    absolute = File.expand_path(relative)
    described_class.store(relative, "relative-document")

    expect(described_class.take(absolute)).to eq("relative-document")
  end

  it "deletes an unclaimed entry" do
    described_class.store(path, "unclaimed")

    described_class.delete(path)

    expect(described_class.take(path)).to be_nil
  end
end
