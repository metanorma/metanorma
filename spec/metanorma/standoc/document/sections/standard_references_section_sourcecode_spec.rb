# frozen_string_literal: true

require "spec_helper"
require "metanorma/standoc/document"

# A references section can list a schema inside a source code block; left
# unmapped, the block never reached the renderers.
RSpec.describe Metanorma::Standoc::Document::Sections::
  StandardReferencesSection do
  let(:section) do
    described_class.from_xml(<<~XML)
      <references normative="false"><p>The schema:</p>
      <sourcecode id="sc"><body>REFSOURCE</body></sourcecode></references>
    XML
  end

  it "keeps a source code block in its written place" do
    expect(section.element_order.map(&:name) - ["text"])
      .to eq(%w[p sourcecode])
  end

  it "reads the source code block" do
    expect(section.sourcecode_blocks.map(&:id)).to eq(["sc"])
  end
end
