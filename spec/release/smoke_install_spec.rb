# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"
require "fileutils"

load File.expand_path("../../script/smoke_install", __dir__)

RSpec.describe SmokeInstall do
  let(:script) { File.expand_path("../../script/smoke_install", __dir__) }

  let(:smoke) { described_class.new }
  let(:install_homes) { [] }
  let(:result) do
    { output: +"", error: +"", success: true, calls: [],
      isolated: nil, cleaned: nil }
  end

  def invoke(*arguments)
    Open3.capture3({ "RUBYOPT" => nil }, RbConfig.ruby, script, *arguments)
  end

  def dry_run_commands(output)
    output.lines.filter_map do |line|
      case line
      when /^gem install: /
        line.split[2, 4]
      when /^version check: /
        line.split.last(2).map { |arg| File.basename(arg) }
      when /^compile /
        line.split[3, 5]
      end
    end
  end

  def expected_commands
    compiles = %w[iso iec oiml iala wmo].map do |flavor|
      %W[compile -t #{flavor} -x xml,html]
    end
    [%w[gem install --norc metanorma-cli], %w[metanorma --version], *compiles]
  end

  def run_with_fake_install(failure = "", *arguments)
    capture_messages
    stub_commands(failure)
    result[:success] = run_smoke(arguments)
    result[:cleaned] = !File.exist?(install_homes.first) if install_homes.any?
    result
  end

  def run_smoke(arguments)
    smoke.parse(arguments)
    smoke.run
    true
  rescue SystemExit => e
    e.success?
  end

  def capture_messages
    allow(smoke).to receive(:puts) { |line| result[:output] << "#{line}\n" }
    allow(smoke).to receive(:warn) { |line| result[:error] << "#{line}\n" }
  end

  def stub_commands(failure)
    allow(smoke).to receive(:system) do |env, *command, chdir:|
      step = command_step(command)
      record_command(step, env, chdir)
      step != failure
    end
  end

  def record_command(step, env, directory)
    if step == "install"
      install_homes << env.fetch("GEM_HOME")
      result[:isolated] = isolated_install?(env, directory)
    else
      result[:calls] << step
    end
  end

  def command_step(command)
    return "install" if command.first == "gem"
    return "version" if command[1] == "--version"

    command.fetch(3)
  end

  def isolated_install?(env, directory)
    home = env.fetch("GEM_HOME")
    home == env["GEM_PATH"] && File.dirname(home) == directory &&
      !File.exist?(home) && env.values_at("RUBYOPT", "RUBYLIB",
                                          "BUNDLE_GEMFILE").all?(&:nil?)
  end

  it "prints the default install, version and all five compile commands",
     :aggregate_failures do
    result = run_with_fake_install("", "--dry-run")
    expect(result).to include(success: true, error: "", calls: [],
                              isolated: nil)
    expect(dry_run_commands(result[:output])).to eq(expected_commands)
  end

  it "accepts a target gem, version and prereleases", :aggregate_failures do
    output, _, status = invoke("--dry-run", "--gem", "custom-cli",
                               "--version", "1.19.0.rc1", "--pre")
    expect(status).to be_success
    expect(output).to include("install --norc custom-cli",
                              "--version 1.19.0.rc1 --pre")
  end

  it "documents its options", :aggregate_failures do
    output, _, status = invoke("--help")
    expect(status).to be_success
    expect(output).to include("--gem", "--version", "--pre", "--dry-run",
                              "--help")
  end

  it "runs in an isolated gem home and removes it afterwards" do
    expect(run_with_fake_install).to include(
      success: true, error: "", isolated: true, cleaned: true,
      calls: %w[version iso iec oiml iala wmo]
    )
  end

  %w[iso iec].each do |flavor|
    it "compiles the #{flavor.upcase} fixture's ISO stage metadata" do
      skip "metanorma-#{flavor} is not in this bundle: the flavour is consumer-declared" unless
        LegacySpecSandbox.flavour_in_bundle?("metanorma-#{flavor}")

      # IEC inherits ISO conversion. The core bundle includes ISO, and the
      # release smoke run exercises the IEC processor itself.
      sample = "spec/fixtures/release/smoke/#{flavor}.adoc"
      compile_sample(sample)
      expect(Dir.glob(sample.sub(/\.adoc\z/, ".{xml,html}")))
        .to contain_exactly(sample.sub(/\.adoc\z/, ".xml"),
                            sample.sub(/\.adoc\z/, ".html"))
    end
  end

  def compile_sample(sample)
    compiler = Metanorma::Compile.new
    compiler.load_flavor("iso")
    compiler.compile(sample, type: "iso", extension_keys: %i[xml html],
                             install_fonts: false)
  rescue SystemExit => e
    raise "Compilation of #{sample} exited with status #{e.status}"
  end

  { "install" => ["gem install", []],
    "version" => ["version check", %w[version]],
    "oiml" => ["compile oiml", %w[version iso iec oiml]] }
    .each do |failure, (step, calls)|
    it "stops immediately and names the failed #{step} step" do
      expect(run_with_fake_install(failure)).to include(
        success: false, error: include("FAILED: #{step}"),
        calls: calls, cleaned: true
      )
    end
  end
end
