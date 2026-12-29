# frozen_string_literal: true

require "spec_helper"

RSpec.describe Gem::Specification, "#runtime_dependencies" do
  %w[0.3.70 0.3.71].each do |version|
    it "excludes Rhoella #{version} because it fails to load on Ruby 3" do
      dependencies = Gem.loaded_specs.fetch("metanorma").runtime_dependencies
      rhoella = dependencies.find { |dep| dep.name == "rhoella" }

      expect(rhoella.requirement)
        .not_to be_satisfied_by(Gem::Version.new(version))
    end
  end
end
