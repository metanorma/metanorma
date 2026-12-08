require "tmpdir"

RSpec.describe "Gem packaging" do
  it "excludes generated spec artifacts even when they are tracked" do
    root = File.expand_path("..", __dir__)
    artifacts = %w[.asciidoc.log.txt test.err.html test.xml]
    tracked_files = ["README.adoc", *artifacts]

    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        tracked_files.each { |path| File.write(path, "") }
        expect(system("git", "init", "--quiet")).to be(true)
        expect(system("git", "add", "--", *tracked_files)).to be(true)

        gemspec = Gem::Specification.load(File.join(root, "metanorma-generic.gemspec"))
        expect(gemspec.files).to eq(["README.adoc"])
      end
    end
  end
end
