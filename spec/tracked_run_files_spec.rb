# frozen_string_literal: true

require "tmpdir"
require "fileutils"

# Specs write and delete the tracked test.xml at the repository root as
# scratch output. The suite snapshots it on start and puts it back on
# finish, so a spec run leaves no deletion for a commit to pick up.
RSpec.describe TrackedRunFiles do
  let(:dir) { Dir.mktmpdir("tracked-run-files") }
  let(:path) { File.join(dir, "test.xml") }

  after { FileUtils.rm_rf(dir) }

  it "tracks the repository root test.xml" do
    expect(described_class::FILES).to include("test.xml")
  end

  it "puts back a file a spec deleted" do
    File.write(path, "<tracked/>")
    files = described_class.new(dir)
    FileUtils.rm_f(path)
    files.restore
    expect(File.read(path)).to eq "<tracked/>"
  end

  it "puts back a file a spec rewrote" do
    File.write(path, "<tracked/>")
    files = described_class.new(dir)
    File.write(path, "<scratch/>")
    files.restore
    expect(File.read(path)).to eq "<tracked/>"
  end

  it "does not create a file that was absent when the suite started" do
    files = described_class.new(dir)
    File.write(path, "<scratch/>")
    files.restore
    expect(File.read(path)).to eq "<scratch/>"
  end
end
