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

  # Identical messages can refer to different violations after recovery.
  # Keep every moved pair and show which opening tags it actually points to.
  def different_parents(path, moved)
    return [] if moved.empty?

    sites = opening_tags(File.read(path), moved.flatten(1))
    moved.filter_map do |old, current|
      first = sites[old]
      second = sites[current]
      next unless different_context?(first, second)

      { jing: first.path, leptris: second.path }
    end
  end

  def different_context?(first, second)
    first && second && first.name == second.name &&
      first.parent&.name != second.parent&.name
  end

  def selected_lines(xml, positions)
    lines = positions.map(&:first).to_h { |number| [number, nil] }
    xml.each_line.with_index(1) do |line, number|
      lines[number] = line if lines.key?(number)
    end
    lines
  end

  def opening_tags(xml, positions)
    lines = selected_lines(xml, positions)
    doc = Leptris::XML.parse(xml, readonly: true)
    doc.xpath("//*").each_with_object({}) do |node, tags|
      line = lines[node.line] or next

      column = Metanorma::Standoc::Validate::SchemaPositions
        .character_column(line, node.source_position[:col_start])
      tags[[node.line, column]] = node
    end
  end

  def replay(validator, schema, directory, record)
    path = input_path(directory, record)
    findings, elapsed = validate(validator, schema, path)
    result = compare(record.fetch("errors"), findings)
    result.merge(
      path: record.fetch("path"), jing_seconds: record.fetch("seconds"),
      leptris_seconds: elapsed,
      different_parents: different_parents(path, result[:moved])
    )
  end

  def validate(validator, schema, path)
    errors = nil
    elapsed = Benchmark.realtime do
      errors = validator.schema_validate_errors(schema, path)
    end
    [errors.map { |e| e.values_at(:line, :column, :message) }, elapsed]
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
