# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "fileutils"
require "metanorma/parity/diagnostic_diff"

RSpec.describe Metanorma::Parity::DiagnosticDiff do # rubocop:disable RSpec/SpecFilePathFormat
  def diagnostic(rule_id, policy, anchor: nil, line: nil, severity: nil)
    span = line && Metanorma::Diagnostic::SourceSpan
      .new(file: "doc.adoc", line: line)
    Metanorma::Diagnostic.new(rule_id: rule_id, policy: policy, severity:,
                              stage: "validation", node_anchor: anchor,
                              source_span: span, message: rule_id)
  end

  def report(*diagnostics)
    Metanorma::Diagnostic::Report.new(document: "doc",
                                      diagnostics: diagnostics)
  end

  def keys(diagnostics)
    diagnostics.map { |d| described_class.key(d) }
  end

  let(:baseline) do
    report(diagnostic("STANDOC_1", "error", anchor: "_a"),
           diagnostic("STANDOC_2", "warning", anchor: "_b"),
           diagnostic("STANDOC_3", "warning", line: 12),
           diagnostic("STANDOC_4", "info", line: 30),
           diagnostic("STANDOC_5", "warning"))
  end

  let(:build) do
    report(diagnostic("STANDOC_1", "error", anchor: "_a"),
           diagnostic("STANDOC_2", "error", anchor: "_b"),
           diagnostic("STANDOC_3", "warning", line: 12),
           diagnostic("STANDOC_4", "info", line: 31),
           diagnostic("STANDOC_5", "warning"),
           diagnostic("STANDOC_5", "warning"),
           diagnostic("STANDOC_6", "warning", anchor: "_c"))
  end

  let(:dir) { Dir.mktmpdir }
  let(:baseline_path) { baseline.write(File.join(dir, "baseline")) }
  let(:build_path) { build.write(File.join(dir, "build")) }

  after { FileUtils.remove_entry(dir) }

  describe ".files" do
    subject(:result) { described_class.files(baseline_path, build_path) }

    it "reports the diagnostics only the build has as added" do
      expect(keys(result.added)).to contain_exactly(
        ["STANDOC_4", [:span, "doc.adoc", 31, nil]],
        ["STANDOC_5", nil],
        ["STANDOC_6", [:anchor, "_c"]],
      )
    end

    it "reports the diagnostics only the baseline has as removed" do
      expect(keys(result.removed))
        .to eq([["STANDOC_4", [:span, "doc.adoc", 30, nil]]])
    end

    it "reports matched diagnostics whose policy differs as changed" do
      changes = result.changed.map do |c|
        [c.key, c.baseline.policy, c.build.policy]
      end
      expect(changes)
        .to eq([[["STANDOC_2", [:anchor, "_b"]], "warning", "error"]])
    end

    it { is_expected.not_to be_empty }
  end

  describe "identical reports" do
    subject(:result) { described_class.files(baseline_path, baseline_path) }

    it "produce an empty diff" do
      expect([result.added, result.removed, result.changed])
        .to eq([[], [], []])
    end

    it { is_expected.to be_empty }
  end

  describe ".key" do
    it "uses the node anchor before the source span" do
      d = diagnostic("STANDOC_1", "error", anchor: "_a", line: 4)
      expect(described_class.key(d)).to eq(["STANDOC_1", [:anchor, "_a"]])
    end
  end

  describe "diagnostics sharing a key" do
    def cited(citation)
      item = diagnostic("iso.style.title", "warning", anchor: "a")
      item.citation = citation
      item
    end

    it "detects a lost publisher citation" do
      diff = described_class.new(report(cited("§4")), report(cited(nil))).diff
      expect(diff.changed.map { |c| c.baseline.citation }).to eq(["§4"])
    end

    it "pairs matching citations before reporting a changed one" do
      baseline = report(cited("§4"), cited("§5"))
      build = report(cited("§5"), cited("§6"))
      changes = described_class.new(baseline, build).diff.changed
      expect(changes.map { |c| [c.baseline.citation, c.build.citation] })
        .to eq([["§4", "§6"]])
    end

    it "detects severity drift even when the policy and anchor agree" do
      before = diagnostic("generic.status", "error", anchor: "a", severity: 1)
      build = diagnostic("generic.status", "error", anchor: "a", severity: 0)
      result = described_class.new(report(before), report(build)).diff
      expect(result.changed.map(&:key)).to eq([described_class.key(before)])
    end

    # Diffs two reports of unanchored "X" diagnostics with these policies.
    def diff_policies(baseline, build)
      described_class.new(
        report(*baseline.map { |p| diagnostic("X", p) }),
        report(*build.map { |p| diagnostic("X", p) }),
      ).diff
    end

    it "removes the entry the build lost, not the first one in order" do
      result = diff_policies(%w[warning error], %w[error])
      expect([result.removed.map(&:policy), result.added, result.changed])
        .to eq([["warning"], [], []])
    end

    it "gives an empty diff when only their order differs" do
      expect(diff_policies(%w[warning error], %w[error warning])).to be_empty
    end

    it "reports a policy change once the same-policy entries are matched" do
      result = diff_policies(%w[warning info], %w[error warning])
      changes = result.changed.map { |c| [c.baseline.policy, c.build.policy] }
      expect([changes, result.added, result.removed])
        .to eq([[%w[info error]], [], []])
    end
  end

  it "reports every build diagnostic as added against an empty baseline" do
    result = described_class.new(report, baseline).diff
    expect(keys(result.added)).to eq(keys(baseline.diagnostics))
  end
end
