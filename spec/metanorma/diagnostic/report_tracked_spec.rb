require_relative "../../spec_helper"
require "open3"

# A compile writes <basename>.diagnostics.json next to its input, so a
# spec run leaves them in the tree. They are build output: none belongs
# in the repository, and a branch that tracks one would put generated
# files on main when it is squash-merged.
RSpec.describe Metanorma::Diagnostic::Report do
  def tracked(pattern)
    root = File.expand_path("../../..", __dir__)
    out, status = Open3.capture2("git", "-C", root, "ls-files", "--", pattern)
    status.success? or skip "not a git checkout"
    out.lines.map(&:strip)
  end

  it "has no written report tracked in the repository" do
    expect(tracked("*.diagnostics.json")).to be_empty
  end
end
