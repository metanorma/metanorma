# frozen_string_literal: true

require "spec_helper"

RSpec.describe Gem::Specification, "#runtime_dependencies" do
  let(:ceradoc) do
    dependencies = Gem.loaded_specs.fetch("metanorma").runtime_dependencies
    dependencies.find { |dep| dep.name == "ceradoc" }
  end

  %w[3.0.1 3.0.2 3.0.3 3.0.4].each do |version|
    it "excludes Ceradoc #{version} which rejects the AsciiDoc bindings" do
      expect(ceradoc.requirement)
        .not_to be_satisfied_by(Gem::Version.new(version))
    end
  end

  it "excludes Ceradoc 3.0.13 which loads lutaml-model alongside lutaml" do
    expect(ceradoc.requirement)
      .not_to be_satisfied_by(Gem::Version.new("3.0.13"))
  end

  it "accepts Ceradoc 3.0.14 which uses lutaml for the AsciiDoc pipeline" do
    expect(ceradoc.requirement).to be_satisfied_by(Gem::Version.new("3.0.14"))
  end

  it "accepts Ceradoc 3.0.23 which ships the Metanorma builder" do
    expect(ceradoc.requirement).to be_satisfied_by(Gem::Version.new("3.0.23"))
  end

  it "excludes Ceradoc 3.0.47 which lacks the Metanorma builder" do
    expect(ceradoc.requirement)
      .not_to be_satisfied_by(Gem::Version.new("3.0.47"))
  end

  context "with the standalone AsciiDoc frontend" do
    let(:ceradoc_adoc) do
      dependencies = Gem.loaded_specs.fetch("metanorma").runtime_dependencies
      dependencies.find { |dep| dep.name == "ceradoc-adoc" }
    end

    it "excludes 2.0.56 which does not autoload MetanormaInput" do
      expect(ceradoc_adoc.requirement)
        .not_to be_satisfied_by(Gem::Version.new("2.0.56"))
    end

    it "accepts 2.0.57 which autoloads MetanormaInput on first parse" do
      expect(ceradoc_adoc.requirement)
        .to be_satisfied_by(Gem::Version.new("2.0.57"))
    end
  end

  %w[0.3.70 0.3.71].each do |version|
    it "excludes Rhoella #{version} because it fails to load on Ruby 3" do
      dependencies = Gem.loaded_specs.fetch("metanorma").runtime_dependencies
      rhoella = dependencies.find { |dep| dep.name == "rhoella" }

      expect(rhoella.requirement)
        .not_to be_satisfied_by(Gem::Version.new(version))
    end
  end
end
