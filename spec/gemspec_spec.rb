require_relative "spec_helper"

# lutaml-model 0.8.215 is broken; main excludes it in the gemspec (959fed1)
RSpec.describe "metanorma.gemspec" do # rubocop:disable RSpec/DescribeClass
  let(:lutaml_model) do
    Gem::Specification
      .load(File.expand_path("../metanorma.gemspec", __dir__))
      .runtime_dependencies.find { |d| d.name == "lutaml-model" }
  end

  it "excludes the broken lutaml-model 0.8.215", :aggregate_failures do
    expect(lutaml_model.requirement).not_to be_satisfied_by(
      Gem::Version.new("0.8.215"),
    )
    expect(lutaml_model.requirement)
      .to be_satisfied_by(Gem::Version.new("0.8.217"))
  end
end
