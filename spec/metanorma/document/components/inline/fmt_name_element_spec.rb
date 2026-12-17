# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Components::Inline::FmtNameElement do
  let(:math) { '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi></math>' }

  it "keeps a stem and its fmt-stem written in the name" do
    name = described_class.from_xml(
      "<fmt-name>Line in <stem id=\"s\" type=\"MathML\">#{math}</stem>" \
      "<fmt-stem type=\"MathML\"><semx element=\"stem\" source=\"s\">#{math}" \
      "</semx></fmt-stem></fmt-name>",
    )

    expect(name.stem.size).to eq(1)
    expect(name.fmt_stem.size).to eq(1)
  end

  it "writes the stem back out" do
    xml = "<fmt-name>Line in <stem id=\"s\" type=\"MathML\">#{math}</stem></fmt-name>"

    expect(described_class.from_xml(xml).to_xml).to include("<stem")
  end
end
