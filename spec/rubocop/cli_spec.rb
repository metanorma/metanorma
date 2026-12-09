require "json"
require "open3"
require "rbconfig"
require "rubocop"

RSpec.describe RuboCop::CLI do
  let(:result) do
    Open3.capture3(
      RbConfig.ruby, Gem.bin_path("rubocop", "rubocop"),
      "--format", "json", "--cache", "false", "--stdin", "lib/utils/version.rb",
      stdin_data: "# frozen_string_literal: true\n",
      chdir: File.expand_path("../..", __dir__)
    )
  end

  it "loads the repository configuration and inspects Ruby code",
     :aggregate_failures do
    output, errors, status = result
    expect(status.exitstatus).to eq(0), errors
    expect(JSON.parse(output).fetch("summary").fetch("inspected_file_count"))
      .to eq(1)
  end
end
