require "spec_helper"

RSpec.describe "README profiling recipe" do # rubocop:disable RSpec/DescribeClass
  let(:readme) { File.read(File.expand_path("../../README.adoc", __dir__)) }
  let(:baseline) do
    readme[%r{mkdir /tmp/mn-baseline.*?^----$}m] or
      raise "baseline recipe not found in README.adoc"
  end

  it "pins the baseline gem" do
    expect(baseline).to include('gem "metanorma", "1.18.6"')
  end

  it "adds the ISO flavor the benchmark compiles" do
    expect(baseline).to include('gem "metanorma-iso"')
  end

  it "prints the wall-clock time to compare with the current total" do
    expect(baseline).to match(/clock_gettime.*wall-clock/m)
  end

  it "documents the switch" do
    expect(readme).to include("METANORMA_PROFILE")
  end

  it "documents the benchmark task" do
    expect(readme).to include("rake bench:tables")
  end
end
