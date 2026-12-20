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

  # isodoc writes an explicit branch-number whole in the autonum marker
  # ("2.1"); the comparison must accept the rendered local label.
  it "matches an explicit branch-number autonum against the rendered local label" do
    root = described_class.parse("standoc", xml)
    labeller = Metanorma::Html::Labeller.new(profile, root: root)
    entry = described_class.numbered_elements(root)
      .find { |e| e[:id] == "sub" }
    label = labeller.label_for(entry[:element])

    expect(label.sequence_value).to eq("1")
    expect(described_class.classify(entry, label)).to eq("differ")
    expect(described_class.classify(entry.merge(number: "2.1"), label))
      .to eq("match")
  end
end
