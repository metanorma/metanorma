require_relative "../spec_helper"
require "open3"

# A spec run rewrites these tracked files (a version bump, a regenerated
# MHTML, new cache hashes) or deletes them. Main tracks them as they are,
# so a branch that changes them would put build output on main when it is
# squash-merged. Compares the index (HEAD in CI) with the merge base.
RSpec.describe "Files a spec run rewrites" do
  SPEC_RUN_OUTPUTS = %w[
    a1.xml.abort
    det_run.doc
    spec/assets/attach.xml
    spec/examples/test.xml
    spec/relatondb/cache/v2/rows/_v/_versions.json
    _attach_attachments
    spec/assets/_attach_attachments
  ].freeze

  def git(*args)
    root = File.expand_path("../..", __dir__)
    out, status = Open3.capture2("git", "-C", root, *args)
    [out, status.success?]
  end

  it "are left as the base branch has them" do
    base, ok = git("merge-base", "origin/main", "HEAD")
    ok or skip "no origin/main to compare with"
    changed, = git("diff", "--cached", "--name-status", base.strip, "--",
                   *SPEC_RUN_OUTPUTS)
    expect(changed.lines.map(&:strip)).to be_empty
  end
end
