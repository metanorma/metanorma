#!/usr/bin/env ruby
# frozen_string_literal: true

# Deterministic CI sharding for the RSpec suite (metanorma#2105).
#
# Splits spec/**/*_spec.rb into N shards so a CI matrix leg runs a fraction
# of the suite. The partition is deterministic across jobs: files are
# sorted by (cost descending, path ascending) and assigned greedily to the
# least-loaded shard (longest-processing-time first).
#
# Cost model:
#   * a committed timing map (.ci/spec_timings.json, {path => seconds},
#     recorded from real runs with `record`) when the file has an entry;
#   * otherwise an estimate from the number of example definitions in the
#     file, with a surcharge for specs that spawn subprocesses (Open3,
#     Process.spawn, IO.popen) — they cost far more than their example count.
#
# Commands:
#   list   --index I --total T [--json]        files of one shard, one per line
#   plan   --total T                           shard sizes and estimated cost
#   run    --index I --total T [--out FILE]    run the shard with rspec, print a
#                                              timing summary (step summary too),
#                                              enforce SPEC_BUDGET_MINUTES
#   record [--out FILE] JSON...                merge rspec JSON timings into
#                                              the timing map
#
# `run` reads its options from the environment when the flags are absent:
# SPEC_SHARD, SPEC_SHARD_TOTAL, SPEC_JSON_OUT, SPEC_BUDGET_MINUTES.

require "json"
require "optparse"
require "rbconfig"

module Metanorma
  module SpecShard
    SPEC_GLOB = "spec/**/*_spec.rb"
    TIMINGS_FILE = ".ci/spec_timings.json"

    EXAMPLE_LINE = /^\s*(?:it|specify|example|scenario|it_behaves_like|
                            include_examples|shared_examples)\b/x
    SUBPROCESS = /Open3|Process\.spawn|IO\.popen|Process\.fork/

    module_function

    def spec_files(root = Dir.pwd)
      Dir.glob(File.join(root, SPEC_GLOB))
        .map { |path| path.sub(%r{\A#{Regexp.escape(root)}/?}, "") }
        .sort
    end

    # Committed timing map, if any: { "spec/foo_spec.rb" => seconds }.
    def timings(root = Dir.pwd)
      path = File.join(root, TIMINGS_FILE)
      return {} unless File.file?(path)

      JSON.parse(File.read(path)).transform_values(&:to_f)
    rescue JSON::ParserError
      {}
    end

    # Estimated cost of one spec file when no recorded timing exists:
    # example definitions plus a surcharge for subprocess-spawning files.
    def estimate_cost(root, file)
      text = File.read(File.join(root, file))
      cost = text.scan(EXAMPLE_LINE).size
      cost += 12 if text.match?(SUBPROCESS)
      cost < 1 ? 1 : cost
    end

    def costs(root = Dir.pwd, files = spec_files(root))
      recorded = timings(root)
      files.to_h do |file|
        [file, recorded.key?(file) ? recorded[file] : estimate_cost(root, file).to_f]
      end
    end

    # Deterministic LPT partition: returns an array of `total` sorted file
    # lists. Every file appears exactly once.
    def partition(files, file_costs, total)
      total = Integer(total)
      raise ArgumentError, "total must be >= 1" if total < 1

      buckets = Array.new(total) { [] }
      loads = Array.new(total, 0.0)
      files.sort_by { |file| [-file_costs.fetch(file, 1.0), file] }.each do |file|
        idx = (0...total).min_by { |i| [loads[i], i] }
        buckets[idx] << file
        loads[idx] += file_costs.fetch(file, 1.0)
      end
      buckets.each(&:sort!)
    end

    def shard_files(index, total, root = Dir.pwd)
      total = Integer(total)
      index = Integer(index)
      unless (1..total).cover?(index)
        raise ArgumentError, "index must be in 1..#{total} (got #{index})"
      end

      files = spec_files(root)
      partition(files, costs(root, files), total)[index - 1]
    end

    # ------------------------------------------------------------------
    # run

    def rspec_bin
      Gem.bin_path("rspec-core", "rspec")
    rescue StandardError
      "rspec"
    end

    def run(index: nil, total: nil, out: nil, budget_minutes: nil, root: Dir.pwd)
      index = (index || ENV["SPEC_SHARD"] || 1).to_i
      total = (total || ENV["SPEC_SHARD_TOTAL"] || 1).to_i
      out ||= ENV["SPEC_JSON_OUT"]
      out ||= "rspec-shard-#{index}.json"
      out = File.expand_path(out, root)
      budget_minutes = (budget_minutes || ENV["SPEC_BUDGET_MINUTES"] || 0).to_f

      files = shard_files(index, total, root)
      started = monotonic
      if files.empty?
        File.write(out, JSON.generate({ "examples" => [], "summary" => {} }))
        status = 0
      else
        args = [RbConfig.ruby, rspec_bin, *files,
                "--format", "json", "--out", out]
        pid = Process.spawn(*args, chdir: root)
        _, status = Process.wait2(pid)
        status = status.exitstatus || 1
      end
      wall = monotonic - started

      summary = summarise(out, index, total, files, wall, budget_minutes)
      report = summary[:markdown]
      puts
      puts report
      append_step_summary(report)

      return status if status != 0

      if summary[:over_budget]
        warn "::error::RSpec shard #{index}/#{total} took #{format('%<w>0.1f', w: wall / 60.0)} min, " \
             "over the #{format('%<b>g', b: budget_minutes)} min budget (SPEC_BUDGET_MINUTES)"
        1
      else
        0
      end
    end

    def run_from_env(root = Dir.pwd)
      run(index: ENV["SPEC_SHARD"], total: ENV["SPEC_SHARD_TOTAL"],
          out: ENV["SPEC_JSON_OUT"], budget_minutes: ENV["SPEC_BUDGET_MINUTES"],
          root: root)
    end

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    # Reads the rspec JSON produced by the shard and returns
    # { markdown:, over_budget:, wall:, examples:, failures: }.
    def summarise(json_path, index, total, files, wall, budget_minutes)
      data = File.file?(json_path) ? JSON.parse(File.read(json_path)) : {}
      examples = Array(data["examples"])
      failures = examples.count { |ex| ex["status"] == "failed" }
      pending = examples.count { |ex| ex["status"] == "pending" }
      by_file = Hash.new { |h, k| h[k] = { examples: 0, seconds: 0.0 } }
      examples.each do |ex|
        file = ex["file_path"].to_s.sub(%r{\A\./}, "")
        by_file[file][:examples] += 1
        by_file[file][:seconds] += example_seconds(ex)
      end
      top = by_file.sort_by { |file, row| [-row[:seconds], file] }.first(10)
      over = budget_minutes.positive? && wall > budget_minutes * 60

      lines = []
      lines << "### RSpec shard #{index}/#{total} — #{files.size} files, " \
               "#{examples.size} examples, #{failures} failed, #{pending} pending — " \
               "**#{format_duration(wall)}** wall" \
               "#{budget_minutes.positive? ? " (budget #{format('%<b>g', b: budget_minutes)} min#{over ? ' — EXCEEDED' : ''})" : ''}"
      unless top.empty?
        lines << ""
        lines << "Slowest files in this shard:"
        lines << ""
        lines << "| file | examples | time |"
        lines << "|---|---:|---:|"
        top.each do |file, row|
          lines << "| `#{file}` | #{row[:examples]} | #{format_duration(row[:seconds])} |"
        end
      end
      lines << ""
      lines << "_Record timings for the shard planner: `script/spec_shard.rb record #{File.basename(json_path)}` (writes #{TIMINGS_FILE})._"

      {
        markdown: lines.join("\n"),
        over_budget: over,
        wall: wall,
        examples: examples.size,
        failures: failures,
      }
    rescue JSON::ParserError
      {
        markdown: "### RSpec shard #{index}/#{total} — no rspec JSON at #{json_path} " \
                  "(#{format_duration(wall)} wall)",
        over_budget: budget_minutes.positive? && wall > budget_minutes * 60,
        wall: wall, examples: 0, failures: 0,
      }
    end

    # rspec's JSON formatter emits the per-example time as "run_time" in
    # some versions and "duration" in others; accept both.
    def example_seconds(example)
      (example["run_time"] || example["duration"] || 0).to_f
    end

    def format_duration(seconds)
      seconds = seconds.to_f
      return format("%.1fs", seconds) if seconds < 60

      "#{(seconds / 60).to_i}m #{(seconds % 60).round}s"
    end

    def append_step_summary(markdown)
      path = ENV["GITHUB_STEP_SUMMARY"]
      return if path.nil? || path.empty?

      File.open(path, "a") { |f| f.puts(markdown) }
    rescue StandardError
      nil
    end

    # ------------------------------------------------------------------
    # record: merge per-example durations from rspec JSON files into the
    # timing map.

    def record(json_paths, out: TIMINGS_FILE, root: Dir.pwd)
      totals = {}
      json_paths.each do |path|
        data = JSON.parse(File.read(path))
        Array(data["examples"]).each do |ex|
          file = ex["file_path"].to_s.sub(%r{\A\./}, "")
          next if file.empty?

          totals[file] = (totals[file] || 0.0) + example_seconds(ex)
        end
      end
      path = File.expand_path(out, root)
      existing = File.file?(path) ? JSON.parse(File.read(path)) : {}
      merged = existing.merge(totals.transform_values { |v| v.round(2) }).sort.to_h
      File.write(path, "#{JSON.pretty_generate(merged)}\n")
      [merged.size, totals.values.sum]
    end

    # ------------------------------------------------------------------
    # CLI

    def main(argv)
      command = argv.shift
      case command
      when "list" then cli_list(argv)
      when "plan" then cli_plan(argv)
      when "run" then cli_run(argv)
      when "record" then cli_record(argv)
      when nil, "-h", "--help"
        puts <<~USAGE
          Usage: script/spec_shard.rb <command> [options]

            list   --index I --total T [--json]     files of one shard
            plan   --total T                        shard sizes and estimated cost
            run    --index I --total T [--out FILE] run the shard, timing summary,
                                                    SPEC_BUDGET_MINUTES enforcement
            record [--out FILE] JSON...             merge rspec JSON timings
        USAGE
        0
      else
        warn "unknown command: #{command}"
        2
      end
    end

    def cli_list(argv)
      opts = { json: false }
      OptionParser.new do |o|
        o.on("--index I", Integer) { |v| opts[:index] = v }
        o.on("--total T", Integer) { |v| opts[:total] = v }
        o.on("--json") { opts[:json] = true }
      end.parse!(argv)
      files = shard_files(opts.fetch(:index, 1), opts.fetch(:total, 1))
      puts(opts[:json] ? JSON.generate(files) : files)
      0
    end

    def cli_plan(argv)
      opts = { total: 1 }
      OptionParser.new do |o|
        o.on("--total T", Integer) { |v| opts[:total] = v }
      end.parse!(argv)
      total = opts[:total]
      files = spec_files
      file_costs = costs
      buckets = partition(files, file_costs, total)
      recorded = timings.size
      puts "spec files: #{files.size} (recorded timings: #{recorded}, rest estimated)"
      puts format("%-6s %6s %12s", "shard", "files", "est. cost")
      buckets.each_with_index do |bucket, i|
        puts format("%-6d %6d %12.1f", i + 1, bucket.size, bucket.sum { |f| file_costs[f] })
      end
      puts format("total: %d files, est. cost %.1f", buckets.sum(&:size), file_costs.values.sum)
      0
    end

    def cli_run(argv)
      opts = {}
      OptionParser.new do |o|
        o.on("--index I", Integer) { |v| opts[:index] = v }
        o.on("--total T", Integer) { |v| opts[:total] = v }
        o.on("--out FILE") { |v| opts[:out] = v }
        o.on("--budget-minutes M", Float) { |v| opts[:budget_minutes] = v }
      end.parse!(argv)
      run(**opts)
    end

    def cli_record(argv)
      opts = {}
      OptionParser.new do |o|
        o.on("--out FILE") { |v| opts[:out] = v }
      end.parse!(argv)
      if argv.empty?
        warn "record needs at least one rspec JSON file"
        return 2
      end
      count, seconds = record(argv, out: opts[:out] || TIMINGS_FILE)
      puts "recorded #{count} files, #{format('%.1f', seconds)}s into #{opts[:out] || TIMINGS_FILE}"
      0
    end
  end
end

if $PROGRAM_NAME == __FILE__
  exit Metanorma::SpecShard.main(ARGV)
end
