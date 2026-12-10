require "json"
require "open3"
require "rbconfig"
require "rubocop"

RSpec.describe RuboCop::CLI do
  let(:result) do
    root = File.expand_path("../..", __dir__)
    Open3.capture3(
      RbConfig.ruby, "-S", "bundle", "exec", "rubocop",
      "--cache", "false", "--format", "json",
      "--stdin", "lib/isodoc/version.rb",
      stdin_data: "module IsoDoc\n  VERSION = \"0.0.0\".freeze\nend\n",
      chdir: root
    )
  end

  it "loads the repository configuration without crashing" do
    _stdout, stderr, status = result
    expect([0, 1]).to include(status.exitstatus), stderr
  end

  it "inspects a Ruby file using the repository configuration" do
    stdout, = result
    expect(JSON.parse(stdout).fetch("summary").fetch("inspected_file_count"))
      .to eq(1)
  end
end
