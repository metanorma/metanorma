# frozen_string_literal: true

# Replay archived Jing results against the same semantic XML, without
# installing Jing. See benchmark/schema_validation.adoc for the input format.
require "benchmark"
require "digest"
require "json"
require_relative "../lib/metanorma/standoc"

module SchemaBenchmark
  module_function

  # Compare the same violation in source order. Engines can list the
  # expected alternatives after the semicolon in different orders.
  def positions(errors)
    errors.group_by { |_, _, message| message.partition(";").first }
      .transform_values { |group| group.map { |e| e.take(2) }.sort }
  end

  def paired_positions(before, after)
    jing = positions(before)
    leptris = positions(after)
    (jing.keys & leptris.keys).flat_map do |message|
      next [] unless jing[message].size == leptris[message].size

      jing[message].zip(leptris[message])
    end
  end

  def compare(before, after)
    pairs = paired_positions(before, after)
    {
      jing_valid: before.empty?,
      leptris_valid: after.empty?,
      jing_errors: before.size,
      leptris_errors: after.size,
      comparable: pairs.size,
      moved: pairs.reject { |old, current| old == current },
    }
  end

  def input_path(directory, record)
    path = File.join(directory, record.fetch("path"))
    return path if Digest::SHA256.file(path).hexdigest == record.fetch("sha256")

    raise "XML differs from the Jing input: #{path}"
  end

  def replay(validator, schema, directory, record)
    path = input_path(directory, record)
    errors = nil
    elapsed = Benchmark.realtime do
      errors = validator.schema_validate_errors(schema, path)
    end
    findings = errors.map { |error| error.values_at(:line, :column, :message) }
    compare(record.fetch("errors"), findings).merge(
      path: record.fetch("path"), jing_seconds: record.fetch("seconds"),
      leptris_seconds: elapsed
    )
  end
end

if $PROGRAM_NAME == __FILE__
  baseline, directory, schema = ARGV
  directory or abort "Usage: #{$PROGRAM_NAME} BASELINE.jsonl XML_DIR [SCHEMA]"
  schema ||= File.expand_path("../lib/metanorma/validate/standoc-compile.rng",
                              __dir__)
  converter = Metanorma::Standoc::Converter.new(:standoc, {})
  validator = converter.validate_class.new(converter)
  File.foreach(baseline) do |line|
    record = JSON.parse(line)
    result = SchemaBenchmark.replay(validator, schema, directory, record)
    puts JSON.generate(result)
  end
end
