# frozen_string_literal: true

require "spec_helper"
require "metanorma/diagnostic/terminal"

RSpec.describe Metanorma::Diagnostic::Terminal do
  def diag(**attrs)
    Metanorma::Diagnostic.new(**attrs)
  end

  let(:diagnostics) do
    [
      diag(rule_id: "STANDOC_7", stage: "validation", policy: "error",
           severity: 1, message: "Bad xref",
           remediation: "Fix the target",
           source_span: Metanorma::Diagnostic::SourceSpan.new(
             file: "doc.adoc", line: 42,
           )),
      diag(rule_id: "STANDOC_2", stage: "parse", policy: "warning",
           severity: 2, message: "Odd markup"),
      diag(rule_id: "STANDOC_9", stage: "validation", policy: "warning",
           severity: 2, message: "Odd ref"),
      diag(rule_id: "STANDOC_10", stage: "validation", policy: "info",
           severity: 3, message: "FYI"),
    ]
  end

  let(:golden) do
    <<~OUT
      parse:
        [warning] STANDOC_2 - Odd markup
      validation:
        [error] STANDOC_7 doc.adoc:42 Bad xref -- Fix the target
        [warning] STANDOC_9 - Odd ref
        [info] STANDOC_10 - FYI
      1 error, 2 warnings
    OUT
  end

  it "matches the golden output" do
    expect(described_class.new(diagnostics).to_s).to eq(golden)
  end

  it "reports zero counts for an empty list" do
    expect(described_class.new([]).to_s).to eq("0 errors, 0 warnings\n")
  end
end
