# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"
require "fileutils"

load File.expand_path("../../script/smoke_install", __dir__)

RSpec.describe SmokeInstall do
  let(:script) { File.expand_path("../../script/smoke_install", __dir__) }

  def invoke(*arguments, env: {})
    Open3.capture3({ "RUBYOPT" => nil }.merge(env), RbConfig.ruby, script,
                   *arguments)
  end

  def with_fake_install(failure = "")
    Dir.mktmpdir("smoke-spec-") do |dir|
      cli = File.join(dir, "fake-cli")
      File.write(cli, <<~SH)
        #!/bin/sh
        if [ "$1" = "--version" ]; then step=version; else step="$3"; fi
        echo "$step" >> "$SMOKE_LOG"
        [ "$SMOKE_FAIL" != "$step" ]
      SH
      File.write(File.join(dir, "gem"), <<~SH)
        #!/bin/sh
        echo "install $GEM_HOME $GEM_PATH" >> "$SMOKE_LOG"
        [ "$SMOKE_FAIL" != install ] || exit 7
        [ -z "$BUNDLE_GEMFILE$RUBYOPT$RUBYLIB" ] || exit 8
        [ ! -e "$GEM_HOME" ] || exit 9
        mkdir -p "$GEM_HOME/bin"
        cp "$SMOKE_CLI" "$GEM_HOME/bin/metanorma"
        chmod +x "$GEM_HOME/bin/metanorma"
      SH
      FileUtils.chmod(0o755, File.join(dir, "gem"))
      log = File.join(dir, "commands.log")
      env = { "PATH" => "#{dir}:#{ENV.fetch('PATH')}",
              "SMOKE_CLI" => cli, "SMOKE_LOG" => log,
              "SMOKE_FAIL" => failure,
              "BUNDLE_GEMFILE" => File.expand_path("../../Gemfile", __dir__) }
      yield env, log
    end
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
    with_fake_install(failure) do |env, log|
      output, error, status = invoke(*arguments, env: env)
      lines = File.exist?(log) ? File.readlines(log, chomp: true) : []
      _, home, path = lines.shift.to_s.split
      return { output: output, error: error, success: status.success?,
               calls: lines, isolated: home && home == path,
               cleaned: home && !File.exist?(home) }
    end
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
