# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Components::Blocks::RequirementComponent do
  # Standoc emits exclude="false" on every component by default.
  it "serializes the default exclude attribute" do
    component = described_class.new(class_attr: "test method")
    xml = component.to_xml

    expect(xml).to include('class="test method"')
    expect(xml).to include('exclude="false"')
  end

  it "carries an explicit exclude value" do
    component = described_class.new(exclude: "true")
    xml = component.to_xml

    expect(xml).to include('exclude="true"')
  end

  it "round-trips an exclude value from XML" do
    component = described_class.from_xml('<component exclude="true"/>')

    expect(component.exclude).to eq("true")
  end
end
