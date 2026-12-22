# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

RSpec.describe Metanorma::Html::Labeller, ".model_class" do
  it "returns the class a name points at" do
    expect(described_class.model_class("Metanorma::Html::Labeller"))
      .to equal(described_class)
  end

  it "returns nil for a class that is not loaded" do
    expect(described_class.model_class("Metanorma::NoSuchModelClass")).to be_nil
  end

  it "finds a class that loads after an earlier miss" do
    name = "Metanorma::LabellerLateModel#{rand(1_000_000)}"
    expect(described_class.model_class(name)).to be_nil

    klass = Class.new
    Metanorma.const_set(name.split("::").last, klass)

    expect(described_class.model_class(name)).to equal(klass)
  ensure
    Metanorma.send(:remove_const, name.split("::").last) if
      Metanorma.const_defined?(name.split("::").last, false)
  end
end
