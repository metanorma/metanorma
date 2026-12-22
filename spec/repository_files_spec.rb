# frozen_string_literal: true

require "open3"

# test.xml at the repository root is tracked on main. It is also in
# .gitignore and is scratch output for many specs, which delete and rewrite
# it, so a commit that picks up a spec run can drop it from the index
# without anyone noticing. Check the index, not the working file.
RSpec.describe "Repository files" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("..", __dir__) }

  it "keeps test.xml tracked at the repository root" do
    out, status = Open3.capture2("git", "-C", root, "ls-files", "--",
                                 "test.xml")
    expect([status.success?, out.strip]).to eq [true, "test.xml"]
  end
end
