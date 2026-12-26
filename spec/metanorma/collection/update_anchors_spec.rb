require "spec_helper"

RSpec.describe "Metanorma::Collection::Renderer#update_anchors1" do # rubocop:disable RSpec/DescribeClass
  let(:files) { instance_double(Metanorma::Collection::FileLookup) }
  let(:renderer) do
    Metanorma::Collection::Renderer.allocate.tap do |r|
      r.instance_variable_set(:@files, files)
    end
  end

  def anchor_node(text)
    Nokogiri::XML("<referenceFrom>#{text}</referenceFrom>").root
  end

  def resolve(text, ids, concat: {})
    allow(files).to receive(:get).with("probe-brochure-fr")
      .and_return(anchors_lookup: ids.to_h { |i| [i, true] })
    node = anchor_node(text)
    renderer.send(:update_anchors1, concat, "probe-brochure-fr",
                  "probe-brochure-fr", node)
    node.text
  end

  it "resolves an anchor to the suffixed id of a documents-inline member" do
    expect(resolve("unitsfr", %w(unitsfr_probe-brochure-fr)))
      .to eq "unitsfr_probe-brochure-fr"
  end

  it "resolves an anchor to the prefixed id" do
    expect(resolve("unitsfr", %w(probe-brochure-fr_unitsfr)))
      .to eq "probe-brochure-fr_unitsfr"
  end

  it "prefers the prefixed id when both exist" do
    ids = %w(probe-brochure-fr_unitsfr unitsfr_probe-brochure-fr)
    expect(resolve("unitsfr", ids)).to eq "probe-brochure-fr_unitsfr"
  end

  it "leaves the anchor unchanged when no element carries it" do
    expect(resolve("unitsfr", %w(other_probe-brochure-fr))).to eq "unitsfr"
  end

  it "reuses the memoised resolution for repeated anchors" do
    concat = {}
    ids = %w(unitsfr_probe-brochure-fr)
    resolve("unitsfr", ids, concat: concat)
    expect(resolve("unitsfr", ids, concat: concat))
      .to eq "unitsfr_probe-brochure-fr"
  end
end
