# frozen_string_literal: true

require "digest"
require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

load File.expand_path("../../script/baseline_archive", __dir__)

RSpec.describe BaselineArchive do
  # The archive drives the metanorma Docker image; runners without
  # Docker (or without the image pulled) skip rather than fail.
  before do
    docker_ready = system("docker", "info", out: File::NULL, err: File::NULL) &&
      system("docker", "image", "inspect", "metanorma/metanorma:1.18.7",
             out: File::NULL, err: File::NULL)
    skip "requires Docker and the metanorma/metanorma:1.18.7 image" unless docker_ready
  end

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
    commit_sample(path)
    path
  end

  def commit_sample(path)
    command("git", "-C", path, "add", ".")
    command("git", "-C", path, "-c", "user.name=Test", "-c",
            "user.email=test@example.com", "commit", "-qm", "Sample")
  end

  def wmo_source
    File.join(root, "wmo-source")
  end

  def make_wmo_source(empty:)
    command("git", "init", "-q", wmo_source)
    dir = FileUtils.mkdir_p(File.join(wmo_source, "sources")).first
    write_wmo_documents(dir) unless empty
    File.write(File.join(dir, "include.adoc"), "== Included section\n")
    commit_sample(wmo_source)
  end

  def write_wmo_documents(dir)
    File.write(File.join(dir, "default.adoc"), "= Default\n:flavor: wmo\n")
    File.write(File.join(dir, "explicit.adoc"),
               "= Explicit\n:mn-document-class: wmo\n:formats: html,pdf\n")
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
      shift 16
      if [ "$flavor" = wmo ]; then
        test ! -e "$checkout/metanorma.yml"
        test "$1" = compile && test "$3" = -x && test "$5" = -o
        test "$7" = --strict && test "$8" = --agree-to-terms
        case "$2:$4" in
          sources/default.adoc:xml,html,doc|sources/explicit.adoc:html|sources/explicit.adoc:pdf) ;;
          sources/default.adoc:pdf)
            if [ "$FAIL_FLAVOR" = pdf ]; then
              echo "[mn2pdf] fatal: invalid XML" >&2
              exit 1
            fi
            echo "[mn2pdf] fatal: Font Stone Sans ITC TT not found" >&2
            exit 1 ;;
          *) exit 2 ;;
        esac
        out="$checkout/${6#/samples/}"
        mkdir -p "$out"
        for ext in $(printf '%s' "$4" | tr ',' ' '); do
          printf 'rendered %s\n' "$ext" > "$out/document.$ext"
        done
        exit
      fi
      test "$1 $2 $3" = "site generate --agree-to-terms"
      test -f "$checkout/metanorma.yml"
      mkdir -p "$checkout/_site/nested"
      printf '%s\n' "$flavor" > "$checkout/_site/nested/a page.html"
      touch "$checkout/_site/.dump.rdb"
    SH
    File.chmod(0o755, File.join(bin, "docker"))
  end

  def site_flavors
    flavors - ["wmo"]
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
    Open3.capture2e(env, RbConfig.ruby, script, *archive_args(fail_flavor))
  end

  def archive_args(mode)
    make_wmo_source(empty: mode == "empty")
    samples = (flavors - ["wmo"]).map { |flavor| "#{flavor}=#{source}" }
    ["--taste-commit", "a" * 40, archive, *samples, "wmo=#{wmo_source}"]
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
    expect(site_flavors.map { |f| manifest_hashes(f) })
      .to eq(site_flavors.map { |f| expected_hashes(f) })
  end

  def wmo_index
    path = "./manifests/mn-samples-wmo.documents.yml"
    YAML.safe_load(command("tar", "-xOzf", archive, path))
  end

  def expected_wmo_documents
    revision = command("git", "-C", wmo_source, "rev-parse", "HEAD").strip
    error = "[mn2pdf] fatal: Font Stone Sans ITC TT not found"
    provenance = {
      "samples_commit" => revision,
      "taste_commit" => "a" * 40,
    }
    [
      provenance.merge("path" => "sources/default.adoc",
                       "formats" => %w[xml html pdf doc],
                       "captured_formats" => %w[xml html doc],
                       "pdf_failure" => error),
      provenance.merge("path" => "sources/explicit.adoc",
                       "formats" => %w[html pdf],
                       "captured_formats" => %w[html pdf]),
    ]
  end

  def expected_wmo_outputs
    %w[
      sources/default.adoc/document.xml sources/default.adoc/document.html
      sources/default.adoc/document.doc sources/explicit.adoc/document.html
      sources/explicit.adoc/document.pdf
    ]
  end

  it "indexes WMO documents and keeps outputs after a licensed font failure",
     :aggregate_failures do
    output, status = capture
    expect(status.success?).to be(true), output
    expect(wmo_index.fetch("documents")).to eq(expected_wmo_documents)
    expect(manifest_hashes("wmo").keys).to match_array(expected_wmo_outputs)
    expect(File).not_to exist(File.join(wmo_source, "_site"))
  end

  it "leaves no archive if a flavor fails", :aggregate_failures do
    output, status = capture(fail_flavor: "iso")
    expect(status.success?).to be(false)
    expect(output).to include("iso: docker run failed:")
    expect(File).not_to exist(archive)
  end

  it "rejects a WMO corpus that has only include files", :aggregate_failures do
    output, status = capture(fail_flavor: "empty")
    expect(status.success?).to be(false)
    expect(output).to include("wmo: no compilable WMO documents")
    expect(File).not_to exist(archive)
  end

  it "leaves no archive on a PDF failure unrelated to fonts",
     :aggregate_failures do
    output, status = capture(fail_flavor: "pdf")
    expect(status.success?).to be(false)
    expect(output).to include("sources/default.adoc: PDF render failed:")
    expect(File).not_to exist(archive)
  end
end
