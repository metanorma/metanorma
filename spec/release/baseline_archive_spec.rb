# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

load File.expand_path("../../script/baseline_archive", __dir__)

RSpec.describe BaselineArchive do
  let(:script) { File.expand_path("../../script/baseline_archive", __dir__) }
  let(:config) do
    YAML.safe_load_file(File.join(File.dirname(script), "baseline_archive.yml"))
  end
  let(:root) { Dir.mktmpdir("baseline-archive") }
  let(:archive) { File.join(root, "trial.tar.gz") }
  let(:source) { sample }

  after { FileUtils.remove_entry(root) }

  def command(*args)
    output, status = Open3.capture2e(*args)
    raise output unless status.success?

    output
  end

  def sample
    path = File.join(root, "source")
    command("git", "init", "-q", path)
    File.write(File.join(path, "metanorma.yml"), "metanorma: {}\n")
    command("git", "-C", path, "add", "metanorma.yml")
    command("git", "-C", path, "-c", "user.name=Test", "-c",
            "user.email=test@example.com", "commit", "-qm", "Sample")
    path
  end

  def fake_docker(bin)
    File.write(File.join(bin, "docker"), <<~'SH')
      #!/bin/sh
      set -eu
      digest="metanorma/metanorma@sha256:$(printf '%064d' 0)"
      if [ "$1" = image ]; then
        test "$5" = "metanorma/metanorma:$EXPECTED_VERSION"
        printf '["%s"]\n' "$digest"
        exit
      fi
      test "$1" = run
      test "${10}" = linux/amd64
      test "${11}" = "$digest"
      checkout=${4%:/samples}
      flavor=${checkout##*/}
      if [ "$flavor" = "$FAIL_FLAVOR" ]; then
        echo "fixture render failed" >&2
        exit 1
      fi
      test -f "$checkout/metanorma.yml"
      mkdir -p "$checkout/_site/nested"
      printf '%s\n' "$flavor" > "$checkout/_site/nested/a page.html"
      touch "$checkout/_site/.dump.rdb"
    SH
    File.chmod(0o755, File.join(bin, "docker"))
  end

  def flavors
    config.fetch("flavors")
  end

  def capture(fail_flavor: "")
    bin = FileUtils.mkdir(File.join(root, "bin")).first
    fake_docker(bin)
    env = {
      "PATH" => [bin, ENV.fetch("PATH")].join(File::PATH_SEPARATOR),
      "EXPECTED_VERSION" => config.fetch("version"),
      "FAIL_FLAVOR" => fail_flavor,
    }
    Open3.capture2e(env, RbConfig.ruby, script, archive, *sample_args)
  end

  def sample_args
    flavors.map { |flavor| "#{flavor}=#{source}" }
  end

  it "selects all five flavors approved for G01 capture" do
    expect(flavors).to contain_exactly("iso", "iec", "oiml", "iala", "wmo")
  end

  def manifest_hashes(flavor)
    path = "./manifests/mn-samples-#{flavor}.ndjson"
    command("tar", "-xOzf", archive, path).lines.to_h do |line|
      line.chomp.split("  ", 2).reverse
    end
  end

  def expected_hashes(flavor)
    html = "./mn-samples-#{flavor}/nested/a page.html"
    content = command("tar", "-xOzf", archive, html)
    { "nested/a page.html" => Digest::SHA256.hexdigest(content) }
  end

  it "archives output and manifests in the ci#504 reader's format",
     :aggregate_failures do
    output, status = capture
    expect(status.success?).to be(true), output
    expect(File).not_to exist(File.join(source, "_site"))
    expect(flavors.map { |f| manifest_hashes(f) })
      .to eq(flavors.map { |f| expected_hashes(f) })
  end

  it "leaves no archive if a flavor fails", :aggregate_failures do
    output, status = capture(fail_flavor: flavors.last)
    expect(status.success?).to be(false)
    expect(output).to include("#{flavors.last}: docker run failed:")
    expect(File).not_to exist(archive)
  end
end
