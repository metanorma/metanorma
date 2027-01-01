# frozen_string_literal: true

require_relative "../diagnostic/report"

module Metanorma
  module Parity
    # Compare the diagnostics of a baseline run with those of a build: the
    # two <basename>.diagnostics.json files, loaded as Diagnostic::Report
    # objects.
    #
    # Diagnostics are matched by rule id and where they point: the node
    # anchor when there is one, else the source span (file, line, column).
    # A key the build has more often than the baseline is added, one it has
    # less often is removed. A matched pair with different severity,
    # policy or citation is changed.
    class DiagnosticDiff
      # One matched diagnostic whose severity, policy or citation changed.
      Change = Struct.new(:key, :baseline, :build)

      Result = Struct.new(:added, :removed, :changed) do
        def empty?
          added.empty? && removed.empty? && changed.empty?
        end
      end

      def self.load(path)
        Diagnostic::Report.from_json(File.read(path, encoding: "UTF-8"))
      end

      def self.files(baseline_path, build_path)
        new(load(baseline_path), load(build_path)).diff
      end

      def self.key(diagnostic)
        place = if diagnostic.node_anchor
                  [:anchor, diagnostic.node_anchor]
                elsif (span = diagnostic.source_span)
                  [:span, span.file, span.line, span.column]
                end
        [diagnostic.rule_id, place]
      end

      def initialize(baseline, build)
        @baseline = baseline
        @build = build
      end

      def diff
        baseline = group(@baseline)
        build = group(@build)
        result = Result.new([], [], [])
        (baseline.keys | build.keys).each do |key|
          compare(key, baseline.fetch(key, []), build.fetch(key, []), result)
        end
        result
      end

      private

      def group(report)
        Array(report.diagnostics).group_by { |d| self.class.key(d) }
      end

      # Match severity, policy and citation first, so reordering one entry
      # does not show up as a change. Pair the rest in report order:
      # a pair is changed, an unpaired baseline entry removed and an
      # unpaired build entry added.
      def compare(key, baseline, build, result)
        before, after = unmatched(baseline, build)
        before.zip(after).each do |b, a|
          a ? result.changed << Change.new(key, b, a) : result.removed << b
        end
        result.added.concat(after.drop(before.size))
      end

      def unmatched(baseline, build)
        build = build.dup
        before = baseline.reject do |b|
          i = build.index do |a|
            a.policy == b.policy && a.severity == b.severity &&
              a.citation == b.citation
          end
          i && build.delete_at(i)
        end
        [before, build]
      end
    end
  end
end
