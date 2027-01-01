# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

RSpec.describe "the metanorma-generic LADL label-style profile" do
  let(:profile_path) do
    File.expand_path("../../../lib/metanorma/generic/label_style.lml", __dir__)
  end
  let(:targets) { %w[in-note in-example after-note] }

  it "loads through Kaleidl.load_profile" do
    profile = Kaleidl.load_profile(profile_path).to_h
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

  def notes_and_examples(prefix)
    %w[note example].map do |type|
      { "id" => "#{prefix}-#{type}", "type" => type, "children" => [] }
    end
  end

  def nested_blocks(block)
    container = {
      "id" => "b", "type" => block, "context" => "#{block.capitalize}Context",
      "children" => notes_and_examples("in")
    }
    clause = {
      "id" => "c", "type" => "clause", "context" => "ClauseContext",
      "children" => [*notes_and_examples("before"), container,
                     *notes_and_examples("after")]
    }
    { "id" => "doc", "type" => "document", "context" => "DocumentContext",
      "children" => [clause] }
  end

  # isodoc nested_notes and nested_examples (xref_gen.rb).
  {
    "table" => %w[1 2], "figure" => %w[1 2], "requirement" => %w[1 1],
    "recommendation" => %w[1 1], "permission" => %w[1 1]
  }.each do |block, (note, example)|
    it "numbers the notes and examples inside a #{block} as isodoc does" do
      engine = Kaleidl::Engine.new(Kaleidl.load_profile(profile_path))
      labels = engine.label(nested_blocks(block)).labels_by_element_id
      numbers = targets.map { |id| labels[id].sequence_value }
      expect(numbers).to eq([note, example, "2"])
    end
  end
end
