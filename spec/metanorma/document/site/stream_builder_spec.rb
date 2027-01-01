# frozen_string_literal: true

require "spec_helper"
require "fileutils"
require "tmpdir"
require "metanorma/document/cli"
require "metanorma/document/site/collection_loader"

# Incremental reuse across to-site builds: unchanged members are not parsed,
# rendered or written again; a change to the member, the anchor index, the site
# configuration, the theme or the output files invalidates just what depends
# on it. The warm site must always equal a cold build byte for byte.
RSpec.describe Metanorma::Document::Site::StreamBuilder do
  let(:root) { Dir.mktmpdir("stream-builder") }
  let(:input) { File.join(root, "input") }
  let(:out) { File.join(root, "site") }
  let(:cache) { File.join(root, "cache") }

  around do |example|
    epoch = ENV.fetch("SOURCE_DATE_EPOCH", nil)
    ENV["SOURCE_DATE_EPOCH"] = "0"
    FileUtils.mkdir_p(input)
    example.run
  ensure
    ENV["SOURCE_DATE_EPOCH"] = epoch
  end

  before { write_pair }

  after { FileUtils.remove_entry(root) }

  def loader
    Metanorma::Document::Site::CollectionLoader
  end

  def cli
    Metanorma::Document::CLI
  end

  def write_member(key, title, sections)
    dir = File.join(input, "documents", key)
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "document.presentation.xml")
    File.write(path, member_xml(title, sections))
    path
  end

  def member_xml(title, sections)
    <<~XML
      <?xml version="1.0"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
        <bibdata><title>#{title}</title></bibdata>
        <sections>
      #{sections}
        </sections>
      </metanorma>
    XML
  end

  def write_pair(scope_text: "First member text.", scope_id: "scope",
                 target: "scope")
    write_member("part-1", "Part one", <<~XML)
      <clause id="#{scope_id}"><title>Scope</title><p>#{scope_text}</p></clause>
      <clause id="assembly"><title>Assembly</title><p>Assembly text.</p></clause>
    XML
    write_member("part-2", "Part two", <<~XML)
      <clause id="scope"><title>Scope</title><p>Second member text.</p></clause>
      <clause id="link"><title>Link</title><p>See <xref target="part-1##{target}">the first scope</xref>.</p></clause>
    XML
  end

  def write_site(brand: "Alpha", theme: "iho")
    File.write(File.join(input, "site.yaml"), <<~YAML)
      title: Test Site
      theme: #{theme}
      brand:
        name: #{brand}
      nav:
        - label: Home
          href: index.html
    YAML
  end

  def options(output = out, cache_dir: cache, **extra)
    cli::ToSiteOptions.new(input: input, output: output, jobs: 1,
                           cache_dir: cache_dir, **extra)
  end

  def build(output = out, **extra)
    allow(described_class).to receive(:fork?).and_return(false)
    loader.build(options(output, **extra))
  end

  def cold_build
    dir = Dir.mktmpdir("cold-site-", root)
    dir_cache = Dir.mktmpdir("cold-cache-", root)
    report = loader.build(cli::ToSiteOptions.new(input: input, output: dir,
                                                 jobs: 1,
                                                 cache_dir: dir_cache))
    [dir, report]
  end

  def files(dir)
    Dir.glob("**/*", base: dir, flags: File::FNM_DOTMATCH)
      .select { |file| File.file?(File.join(dir, file)) }
      .sort.to_h { |file| [file, File.binread(File.join(dir, file))] }
  end

  def freeze_mtimes(dir)
    stamp = Time.at(1_000_000)
    Dir.glob("**/*", base: dir).each do |relative|
      path = File.join(dir, relative)
      File.utime(stamp, stamp, path) if File.file?(path)
    end
  end

  def mtime(path)
    File.mtime(path).to_i
  end

  def forbid_parsing_except(name)
    allow(loader).to receive(:parse)
      .and_wrap_original do |original, file, *rest|
      raise "unchanged member parsed: #{file}" unless file.include?(name)

      original.call(file, *rest)
    end
  end

  # Scenario helpers carry one build scenario each: setup, rebuild and its
  # assertions; their length is the scenario, not branching complexity.
  # rubocop:disable Metrics/AbcSize
  def expect_reuse
    report = build
    expect(report.failed?).to be(false)
    unchanged = files(out)
    expect(unchanged.keys).to include("part-1/clauses/1.html",
                                      "part-2/clauses/1.html")
    freeze_mtimes(out)

    allow(loader).to receive(:parse).and_raise("unchanged member parsed")
    allow(Metanorma::Html::Generator).to receive(:renderer_for)
      .and_raise("unchanged member rendered")
    again = build

    expect(again.to_h).to eq(report.to_h)
    expect(files(out)).to eq(unchanged)
    expect(mtime(File.join(out, "part-1/clauses/1.html"))).to eq(1_000_000)
    expect(mtime(File.join(out, "part-2/clauses/1.html"))).to eq(1_000_000)
  end

  def expect_changed_member_reuse
    build
    freeze_mtimes(out)
    write_pair(scope_text: "First member revised.")
    cold_dir, cold_report = cold_build
    cold_files = files(cold_dir)
    forbid_parsing_except("part-1")
    report = build

    expect(report.to_h).to eq(cold_report.to_h)
    expect(files(out)).to eq(cold_files)
    expect(File.read(File.join(out, "part-1/clauses/1.html")))
      .to include("First member revised.")
    expect(mtime(File.join(out, "part-1/clauses/1.html"))).not_to eq(1_000_000)
    expect(mtime(File.join(out, "part-2/clauses/1.html"))).to eq(1_000_000)
  end

  def expect_changed_anchors_rebuild
    first = build
    freeze_mtimes(out)
    write_pair(scope_id: "renamed")
    cold_dir, cold_report = cold_build
    report = build

    expect(first.missing_links).to be_empty
    expect(report.missing_links).to include("part-2: part-1#scope")
    expect(report.to_h).to eq(cold_report.to_h)
    expect(files(out)).to eq(files(cold_dir))
    expect(mtime(File.join(out, "part-2/clauses/2.html"))).not_to eq(1_000_000)
  end

  def expect_config_and_theme_rebuild
    write_site(brand: "Alpha", theme: "iho")
    build
    freeze_mtimes(out)

    write_site(brand: "Beta", theme: "iho")
    build
    expect(File.read(File.join(out, "part-1/clauses/1.html")))
      .to include("Beta")
    expect(mtime(File.join(out, "part-1/clauses/1.html"))).not_to eq(1_000_000)

    freeze_mtimes(out)
    write_site(brand: "Beta", theme: "standoc")
    cold_dir, cold_report = cold_build
    report = build

    expect(report.to_h).to eq(cold_report.to_h)
    expect(files(out)).to eq(files(cold_dir))
    expect(mtime(File.join(out, "part-1/clauses/1.html"))).not_to eq(1_000_000)
  end

  def expect_stale_output_rebuild
    build
    cold_dir, cold_report = cold_build
    cold_files = files(cold_dir)
    freeze_mtimes(out)

    File.delete(File.join(out, "part-1/clauses/1.html"))
    forbid_parsing_except("part-1")
    build

    expect(files(out)).to eq(cold_files)
    expect(mtime(File.join(out, "part-2/clauses/1.html"))).to eq(1_000_000)

    allow(loader).to receive(:parse).and_call_original
    Dir.glob(File.join(cache, "*.pages.json")).each do |file|
      File.write(file, "{not json")
    end
    report = build

    expect(report.to_h).to eq(cold_report.to_h)
    expect(files(out)).to eq(cold_files)
  end

  def expect_cli_default_jobs
    parsed = cli.parse_to_site_options([input, "-o", out])
    expect(parsed.jobs).to eq(cli::DEFAULT_JOBS)
    expect(parsed.jobs).to be > 1
    expect(parsed.cache_dir).to be_nil

    explicit = cli.parse_to_site_options(
      [input, "-o", out, "--jobs", "1", "--cache-dir", cache],
    )
    expect(explicit.jobs).to eq(1)
    expect(explicit.cache_dir).to eq(cache)
  end

  def expect_parallel_build_same_site
    dir, cold_report = cold_build
    options = cli::ToSiteOptions.new(input: input, output: out,
                                     cache_dir: cache)
    report = loader.build(options)
    again = loader.build(options)

    expect(report.to_h).to eq(cold_report.to_h)
    expect(again.to_h).to eq(cold_report.to_h)
    expect(files(out)).to eq(files(dir))
  end
  # rubocop:enable Metrics/AbcSize

  it "reuses unchanged members without parsing, rendering or writing" do
    expect_reuse
  end

  it "rebuilds only the changed member when its anchors stay the same" do
    expect_changed_member_reuse
  end

  it "rebuilds other members when a member's anchors change" do
    expect_changed_anchors_rebuild
  end

  it "rebuilds pages when the site configuration or theme changes" do
    expect_config_and_theme_rebuild
  end

  it "rebuilds when cached output files or cache records are stale" do
    expect_stale_output_rebuild
  end

  it "defaults to bounded parallel jobs in the to-site CLI" do
    expect_cli_default_jobs
  end

  it "builds the same site with the default parallel jobs" do
    expect_parallel_build_same_site
  end
end
