# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

RSpec.describe Metanorma::Standoc::Document::Sections::FloatingTitle do
  it "reads a floating title's inline content" do
    title = described_class.from_xml(
      '<floating-title depth="3">Annex <em>files</em></floating-title>',
    )

    expect(title.to_xml).to include("Annex <em>files</em>")
  end
end
