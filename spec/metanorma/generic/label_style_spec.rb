# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

RSpec.describe "the metanorma-generic LADL label-style profile" do
  let(:profile_path) do
    File.expand_path("../../../lib/metanorma/generic/label_style.lml", __dir__)
  end

  # The bundle must declare kaleidl itself, not reach it only through
  # metanorma-document, and the retired ladl gem must not resolve.
  it "runs on a kaleidl the bundle declares directly" do
    expect(Bundler.definition.dependencies.map(&:name)).to include("kaleidl")
  end

  it "does not resolve the retired ladl gem anywhere in the bundle" do
    expect(Bundler.load.specs.map(&:name)).not_to include("ladl")
  end

  it "loads through Kaleidl.load_profile" do
    profile = Kaleidl.load_profile(profile_path)
    style = profile["instances"].find { |i| i["type"] == "LabelStyle" }
    expect(style["properties"]["name"]).to eq("Generic Label Style")
    expect(style["properties"]["labellers"]).not_to be_empty
  end

  it "numbers subfigures with the figure number and a hyphen" do
    tree = {
      "id" => "doc", "type" => "document", "context" => "DocumentContext",
      "children" => [
        { "id" => "fig", "type" => "figure",
          "children" => [{ "id" => "sub1", "type" => "subfigure", "children" => [] },
                         { "id" => "sub2", "type" => "subfigure", "children" => [] }] },
      ],
    }
    labels = Kaleidl::Engine.new(Kaleidl.load_profile(profile_path)).label(tree)
      .labels_by_element_id

    expect(%w[sub1 sub2].map { |id| labels[id].value })
      .to eq(["Figure 1-1", "Figure 1-2"])
  end
end
