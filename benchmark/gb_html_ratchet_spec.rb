# frozen_string_literal: true

# GB HTML corpus ratchet (metanorma#2126): the table-heavy and
# formula-heavy sinocrypt standards that drive the corpus build cost,
# compiled through the real GB HTML pipeline. Like the OIML ratchet the
# wall-time budgets are deliberately loose and machine-relative (they
# catch quadratic regressions, not runner noise); allocation budgets are
# machine-independent and catch per-call document/path churn.
#
# The corpus is checked out at .deps/sinocrypt-docs by the benchmark
# workflow, or located through SINOCRYPT_DOCS / ~/src/sinocrypt/docs.
# Never loaded by the gem's pure suite.

# Keep Relaton queries local: the corpus compile must not depend on
# network latency. Set before relaton loads; an explicit value wins.
ENV["RELATON_USE_API"] ||= "0"

require "rspec"
require "fileutils"
require "tmpdir"
require "metanorma"
require "metanorma-gb"
require "metanorma/log"

module GbHtmlRatchet
  ROOT = File.expand_path("..", __dir__)
  PHASES = %w[semantic presentation html].freeze

  DOCS = [
    ENV.fetch("SINOCRYPT_DOCS", nil),
    File.join(ROOT, ".deps", "sinocrypt-docs"),
    File.join(Dir.home, "src", "sinocrypt", "docs"),
  ].compact.find { |dir| File.directory?(dir) }

  # Budgets are per document: wall-clock seconds per phase and total,
  # plus total allocated objects.
  CASES = [
    {
      name: "table-heavy gbt-29829-2022",
      source: "sources/gbt-29829-2022/gbt-29829-2022-zh.adoc",
      seconds: { total: 240, semantic: 60, presentation: 160, html: 45 },
      allocated: 130_000_000,
    },
    {
      name: "formula-heavy gbt-15852-1-2020",
      source: "sources/gbt-15852-1-2020/gbt-15852-1-2020-zh.adoc",
      seconds: { total: 100, semantic: 30, presentation: 50, html: 35 },
      allocated: 70_000_000,
    },
  ].freeze

  def self.docs!
    DOCS or abort(
      "sinocrypt/docs corpus not found (set SINOCRYPT_DOCS or check out " \
      "the corpus at .deps/sinocrypt-docs)",
    )
  end

  def self.chrome!
    docs = docs!
    script = File.join(docs, "scripts", "build_site_chrome.rb")
    return unless File.file?(script)

    missing = CASES.any? do |candidate|
      source = File.join(docs, candidate[:source])
      !File.file?(source.sub(/\.adoc\z/, ".site-chrome.yaml"))
    end
    system("ruby", script, chdir: docs, exception: true) if missing
  end

  def self.compile(candidate)
    docs = docs!
    source = ratchet_source(docs, candidate)
    phases = watch_phases
    Dir.mktmpdir("gb-ratchet") do |out|
      measure(source, docs, out).merge(phases: phases)
    end
  ensure
    Metanorma::Log.reset!
  end

  def self.ratchet_source(docs, candidate)
    source = File.join(docs, candidate[:source])
    File.file?(source) or abort("ratchet source missing: #{source}")
    source
  end

  def self.watch_phases
    phases = {}
    Metanorma::Log.reset!
    Metanorma::Log.configure { |config| config.sink = phase_sink(phases) }
    phases
  end

  def self.phase_sink(phases)
    lambda do |event|
      attrs = event.attributes
      next unless attrs && attrs["metanorma.phase"]

      # The pipeline emits stage names as strings and output extensions
      # (:presentation, :html) as symbols.
      phases[attrs["metanorma.phase"].to_s] =
        attrs["metanorma.duration_ms"].to_f / 1000.0
    end
  end

  def self.measure(source, docs, out)
    GC.start
    before = GC.stat
    compiler, elapsed = timed_compile(source, docs, out)
    {
      errors: compiler.errors,
      elapsed: elapsed,
      allocated: GC.stat[:total_allocated_objects] -
        before[:total_allocated_objects],
      html_bytes: html_bytes(source, out),
    }
  end

  def self.timed_compile(source, docs, out)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    compiler = Metanorma::Compile.new
    compiler.compile(source, compile_options(docs, out))
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    [compiler, elapsed]
  end

  def self.compile_options(docs, out)
    {
      type: "gb",
      extension_keys: [:html],
      agree_to_terms: true,
      install_fonts: false,
      novalid: true,
      output_dir: out,
      base_dir: docs,
      progress: false,
    }
  end

  def self.html_bytes(source, out)
    html = File.join(out, "#{File.basename(source, '.adoc')}.html")
    File.file?(html) ? File.size(html) : 0
  end

  def self.failures(candidate, result)
    list = []
    list << "compile errors: #{result[:errors].inspect}" unless
      result[:errors].empty?
    list << "no HTML output" unless result[:html_bytes].positive?
    limits(candidate, result).each do |name, actual, budget|
      list << "#{name} #{actual.inspect} >= #{budget}" unless
        actual.is_a?(Numeric) && actual < budget
    end
    list
  end

  def self.limits(candidate, result)
    [
      ["total", result[:elapsed], candidate[:seconds][:total]],
      *PHASES.map do |phase|
        [phase, result[:phases][phase], candidate[:seconds][phase.to_sym]]
      end,
      ["allocated", result[:allocated], candidate[:allocated]],
    ]
  end

  def self.report(candidate, result)
    template = "[gb-ratchet] %s: total=%.1fs semantic=%.1fs " \
               "presentation=%.1fs html=%.1fs allocated=%d html_bytes=%d"
    RSpec.configuration.reporter.message(
      format(template, *report_args(candidate, result)),
    )
  end

  def self.report_args(candidate, result)
    phases = result[:phases]
    [candidate[:name], result[:elapsed], phases["semantic"].to_f,
     phases["presentation"].to_f, phases["html"].to_f,
     result[:allocated], result[:html_bytes]]
  end
end

RSpec.describe GbHtmlRatchet do
  before { described_class.chrome! }

  described_class::CASES.each do |candidate|
    it "compiles #{candidate[:name]} within budget" do
      result = described_class.compile(candidate)
      described_class.report(candidate, result)
      expect(described_class.failures(candidate, result)).to be_empty
    end
  end
end
