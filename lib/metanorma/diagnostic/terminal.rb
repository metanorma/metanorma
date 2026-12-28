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
      UNKNOWN_STAGE = "unknown"

      def initialize(diagnostics)
        @diagnostics = Array(diagnostics)
      end

      def to_s
        lines = []
        group_by_stage.each do |stage, items|
          lines << "#{stage}:"
          append_findings(lines, items)
        end
        lines << summary
        "#{lines.join("\n")}\n"
      end

      private

      def append_findings(lines, items)
        items.group_by(&:namespace).each do |namespace, findings|
          lines << "  #{namespace}:" if namespace
          indent = namespace ? "    " : "  "
          findings.each { |d| lines << "#{indent}#{line(d)}" }
        end
      end

      # Known stages come first, in pipeline order. A stage outside
      # Diagnostic::STAGES (the model checks values only on validate!)
      # follows them, by name; diagnostics without a stage (stage is
      # optional on the model) go under UNKNOWN_STAGE, last.
      def group_by_stage
        @diagnostics.group_by { |d| stage_label(d) }
          .sort_by { |stage, _| stage_rank(stage) }
      end

      def stage_rank(stage)
        stage == UNKNOWN_STAGE and return [2, 0, ""]
        i = Diagnostic::STAGES.index(stage)
        i ? [0, i, ""] : [1, 0, stage]
      end

      def stage_label(diag)
        s = diag.stage.to_s
        s.empty? ? UNKNOWN_STAGE : s
      end

      def line(diag)
        out = "[#{diag.policy}] #{diag.rule_id} #{location(diag)} " \
              "#{one_line(diag.message)}"
        r = one_line(diag.remediation)
        r.empty? or out += " -- #{r}"
        out
      end

      # Message templates (STANDOC_10, the MathML ones) embed newlines;
      # each line break, with the whitespace around it, becomes one space
      # so the diagnostic stays on its own line.
      def one_line(text)
        text.to_s.gsub(/\s*\R\s*/, " ").strip
      end

      # The source file position when the span names a file, plus the
      # node ("ID <anchor or id>", as err.html shows it). Without a file,
      # a span line is an XML line: it is qualified by the node, or
      # labelled "line N", never printed bare. A column means nothing
      # without its line, so a column-only span adds no position.
      def location(diag)
        span = diag.source_span
        pos = position(span)
        node = node_ref(diag)
        if span&.file then file_location(span.file, pos, node)
        elsif node then [node, pos].reject(&:empty?).join(":")
        elsif !pos.empty? then "line #{pos}"
        else NO_LOCATION
        end
      end

      def position(span)
        span&.line or return ""
        [span.line, span.column].compact.join(":")
      end

      def file_location(file, pos, node)
        out = [file, pos].reject(&:empty?).join(":")
        node ? "#{out} (#{node})" : out
      end

      def node_ref(diag)
        ref = [diag.node_anchor, diag.node_id].find { |v| !v.to_s.empty? }
        ref && "ID #{ref}"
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
