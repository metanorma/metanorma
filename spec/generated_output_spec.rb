require "open3"

RSpec.describe "Generated test output" do
  it "ignores scratch files that would otherwise enter the gem" do
    paths = %w[det_run.doc test.html.err tmp_det.presentation.xml]
    root = File.expand_path("..", __dir__)
    output, status = Open3.capture2("git", "check-ignore", "--no-index", "--",
                                    *paths, chdir: root)

    expect(status.success?).to be true
    expect(output.lines.map(&:chomp)).to match_array(paths)
  end
end
