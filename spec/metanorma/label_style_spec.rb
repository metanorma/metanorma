# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

RSpec.describe "the metanorma-generic LADL label-style profile" do
  let(:profile_path) do
    File.expand_path("../../lib/metanorma/generic/label_style.lml", __dir__)
  end

  it "loads through Kaleidl.load_profile" do
    profile = Kaleidl.load_profile(profile_path)
    style = profile["instances"].find { |i| i["type"] == "LabelStyle" }
    expect(style["properties"]["name"]).to eq("Generic Label Style")
    expect(style["properties"]["labellers"]).not_to be_empty
  end
end
