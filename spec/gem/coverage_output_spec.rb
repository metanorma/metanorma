# frozen_string_literal: true

require "spec_helper"
require "open3"

# A spec run rewrites every file under the SimpleCov coverage path, so a
# tracked or unignored path puts generated coverage into the next commit.
RSpec.describe "Spec coverage output" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("../..", __dir__) }
  let(:path) { SimpleCov.coverage_path }

  def git(*args)
    Open3.capture2("git", "-C", root, *args)
  end

  it "is written to a path with no tracked files" do
    expect(git("ls-files", "--", path).first).to be_empty
  end

  it "is written to a path git ignores" do
    ignored = git("check-ignore", "--no-index", "-q",
                  File.join(path, "index.html")).last
    expect(ignored).to be_success
  end
end
