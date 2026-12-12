# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

RSpec.describe "the metanorma-generic LADL label-style profile" do
  let(:profile_path) do
    File.expand_path("../../lib/metanorma/generic/label_style.lml", __dir__)
  end

  it "loads through Kaleidl.load_profile" do
    profile = Kaleidl.load_profile(profile_path)
    expect(profile).to be_a(Kaleidl::Profile)
    expect(profile.style.name).to eq("Generic Label Style")
    expect(profile.labeller_names).not_to be_empty
  end
end
