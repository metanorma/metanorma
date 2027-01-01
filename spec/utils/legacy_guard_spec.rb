# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require "json"

# metanorma-utils 2.0.18 is archived and absorbed into the consolidated
# gem. A flavor that still requires "metanorma-utils" must not be able to
# clobber the core Log diagnostics or UUID helpers (metanorma#2165). The
# legacy load order is global, so each order runs in its own process.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Utils::LegacyGuard do
  # rubocop:enable RSpec/SpecFilePathFormat
  def core_lib
    File.expand_path("../../lib", __dir__)
  end

  def legacy_lib
    File.expand_path("../fixtures/legacy-metanorma-utils/lib", __dir__)
  end

  def expected_stable_uuid
    Metanorma::Utils.stable_uuid("one", "two")
  end

  def uuid_pattern
    /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/
  end

  def expected
    {
      "add_preserved" => true,
      "add_file" => end_with("/lib/utils/log.rb"),
      "uuid_preserved" => true,
      "stable_preserved" => true,
      "anchor_preserved" => true,
      "diagnostics" => [%w(ERR_ONE lift)],
      "random_uuid" => match(uuid_pattern),
      "stable_uuid" => expected_stable_uuid,
      "anchor" => match(/\A_[0-9a-f-]{36}\z/),
    }
  end

  def standalone_script
    <<~RUBY
      require "metanorma-utils"
      print Metanorma::Utils::Log.instance_method(:add).source_location.first
    RUBY
  end

  def run_ruby(script, load_paths:)
    args = load_paths.flat_map { |path| ["-I", path] }
    Open3.capture3(RbConfig.ruby, *args, "-e", script)
  end

  # Under Bundler the child process gets this gem's own lib on its load path.
  def run_ruby_unbundled(script, load_paths:)
    Bundler.with_unbundled_env { run_ruby(script, load_paths: load_paths) }
  end

  def probe(require_legacy_first: false)
    stdout, stderr, status = run_ruby(
      probe_script(require_legacy_first: require_legacy_first),
      load_paths: [legacy_lib, core_lib],
    )
    [JSON.parse(stdout), stderr, status]
  end

  def probe_script(require_legacy_first:)
    <<~RUBY
      require "json"
      #{'require "metanorma-utils"' if require_legacy_first}
      require "metanorma"

      add_before = Metanorma::Utils::Log.instance_method(:add).source_location
      uuid_before = Metanorma::Utils.method(:random_uuid).source_location
      stable_before = Metanorma::Utils.method(:stable_uuid).source_location
      anchor_before = Metanorma::Utils.method(:anchor_or_uuid).source_location

      required = #{require_legacy_first ? 'nil' : 'require "metanorma-utils"'}

      log = Metanorma::Utils::Log.new(
        ERR_ONE: { error: "bad thing", category: "Style", severity: 1 },
      )
      log.add(:ERR_ONE, "x", display: false, stage: :lift)

      puts JSON.generate(
        required: required,
        add_preserved:
          Metanorma::Utils::Log.instance_method(:add).source_location == add_before,
        add_file: Metanorma::Utils::Log.instance_method(:add).source_location.first,
        uuid_preserved:
          Metanorma::Utils.method(:random_uuid).source_location == uuid_before,
        stable_preserved:
          Metanorma::Utils.method(:stable_uuid).source_location == stable_before,
        anchor_preserved:
          Metanorma::Utils.method(:anchor_or_uuid).source_location == anchor_before,
        diagnostics: log.diagnostics.map { |d| [d.rule_id, d.stage] },
        random_uuid: Metanorma::Utils.random_uuid,
        stable_uuid: Metanorma::Utils.stable_uuid("one", "two"),
        anchor: Metanorma::Utils.anchor_or_uuid,
      )
    RUBY
  end

  it "ignores legacy metanorma-utils required after metanorma",
     :aggregate_failures do
    result, stderr, status = probe
    expect(status).to be_success, stderr
    expect(result).to include(expected.merge("required" => false))
    expect(stderr).to include(described_class::WARNING)
  end

  it "restores core Log and UUID helpers when legacy loads before metanorma",
     :aggregate_failures do
    result, stderr, status = probe(require_legacy_first: true)
    expect(status).to be_success, stderr
    expect(result).to include(expected.merge("required" => nil))
    expect(stderr).to include(described_class::WARNING)
  end

  it "leaves the legacy gem usable standalone when metanorma is not loaded",
     :aggregate_failures do
    stdout, stderr, status =
      run_ruby_unbundled(standalone_script, load_paths: [legacy_lib])
    expect(status).to be_success, stderr
    expect(stdout).to start_with(legacy_lib)
    expect(stderr).not_to include("DEPRECATION")
  end
end
