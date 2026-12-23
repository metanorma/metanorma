# frozen_string_literal: true

require "spec_helper"
require "open3"

# A compile or collection render writes <basename>.diagnostics.json beside
# its input (Metanorma::Diagnostic::Report). Specs that render fixtures in
# place leave those reports under spec/fixtures; they are run output, so
# none may be tracked, and git must ignore them so they stay out of commits.
RSpec.describe "Spec fixture diagnostics output" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("../..", __dir__) }
  let(:incremental) { "spec/fixtures/collection/incremental" }

  def git(*args)
    Open3.capture2("git", "-C", root, *args)
  end

  it "has no tracked diagnostics report under spec/fixtures" do
    expect(git("ls-files", "--", "spec/fixtures/**/*.diagnostics.json").first)
      .to be_empty
  end

  %w(collection.diagnostics.json
     documents/part1-terms.diagnostics.json).each do |file|
    it "ignores #{file} in the incremental collection fixture" do
      path = File.join(incremental, file)
      expect(git("check-ignore", "--no-index", "-q", path).last).to be_success
    end
  end
end
