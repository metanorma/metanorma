# frozen_string_literal: true

require "spec_helper"
load File.expand_path("../../script/label_parity.rb", __dir__)

RSpec.describe LabelParity do
  let(:fixtures) { File.expand_path("../fixtures", __dir__) }
  let(:profile) { File.join(fixtures, "ladl/label_style.lml") }
  let(:xml) { File.join(fixtures, "label_parity/invented.presentation.xml") }

  it "counts matches, differences and unlabeled items against isodoc" do
    result = described_class.run("standoc", profile, xml)
    expect(result.slice("targets", "match", "differ", "unlabeled"))
      .to eq("targets" => 6, "match" => 2, "differ" => 1, "unlabeled" => 3)
    expect(result["samples"]).to include(
      a_string_starting_with("differ sub"),
      a_string_starting_with("unlabeled extra"),
    )
  end
end
