# frozen_string_literal: true

require_relative "../diagnostic"

module Metanorma
  class Diagnostic < Lutaml::Model::Serializable
    # Plain-text diagnostic report: one line per diagnostic, grouped by
    # stage, followed by an error/warning summary line.
    #
    #   [error] STANDOC_7 doc.adoc:42 Unresolved xref -- Fix the target
    class Terminal
      NO_LOCATION = "-"

      def initialize(diagnostics)
        @diagnostics = Array(diagnostics)
      end

      def to_s
        lines = []
        group_by_stage.each do |stage, items|
          lines << "#{stage}:"
          items.each { |d| lines << "  #{line(d)}" }
        end
        lines << summary
        "#{lines.join("\n")}\n"
      end

      private

      def group_by_stage
        stages = Diagnostic::STAGES
        @diagnostics.group_by { |d| d.stage.to_s }
          .sort_by { |stage, _| [stages.index(stage) || stages.size, stage] }
      end

      def line(diag)
        out = "[#{diag.policy}] #{diag.rule_id} #{location(diag)} " \
              "#{diag.message}"
        r = diag.remediation.to_s
        r.empty? or out += " -- #{r}"
        out
      end

      def location(diag)
        span = diag.source_span
        span or return NO_LOCATION
        [span.file, span.line, span.column].compact.join(":")
          .then { |s| s.empty? ? NO_LOCATION : s }
      end

      def summary
        errors = @diagnostics.count { |d| d.policy == "error" }
        warnings = @diagnostics.count { |d| d.policy == "warning" }
        "#{count(errors, 'error')}, #{count(warnings, 'warning')}"
      end

      def count(num, word)
        "#{num} #{word}#{'s' unless num == 1}"
      end
    end
  end
end
