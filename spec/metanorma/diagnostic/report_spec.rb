# frozen_string_literal: true

require "spec_helper"
require "json"
require "tmpdir"
require "metanorma/diagnostic/report"

RSpec.describe Metanorma::Diagnostic::Report do
  let(:entries) do
    [
      { error_id: "STANDOC_1", severity: 0, error: "Aborting", context: "",
        line: "000000", anchor: nil, id: nil },
      { error_id: "STANDOC_7", severity: 1, error: "Bad xref",
        context: "<xref/>", line: "000042", anchor: "_a", id: "_b",
        file: "doc.adoc", remediation: "Fix target" },
      { error_id: "STANDOC_9", severity: 2, error: "Odd", context: "",
        line: "000003", anchor: "_c", id: "_d" },
      { error_id: "STANDOC_10", severity: 3, error: "FYI", context: "",
        line: "000000", anchor: nil, id: nil },
    ]
  end
  let(:log) { double("log", messages: entries) }
  let(:report) { described_class.from_log(log, document: "doc") }

  it "has one diagnostic per log entry with mapped policies" do
    expect(report.diagnostics.map(&:policy))
      .to eq(%w(error error warning info))
  end

  it "round-trips through JSON into equal diagnostics" do
    restored = described_class.from_json(report.to_json)
    expect(restored.document).to eq("doc")
    expect(restored.diagnostics).to eq(report.diagnostics)
    expect(restored).to eq(report)
  end

  context "with a real Metanorma::Utils::Log" do
    let(:log) do
      Metanorma::Utils::Log.new(
        { DIAG_E: { category: "C", error: "serious %s", severity: 1 },
          DIAG_W: { category: "C", error: "minor", severity: 2 },
          DIAG_I: { category: "D", error: "note", severity: 3 } },
      ).tap do |l|
        allow(l).to receive(:warn)
        l.add("DIAG_E", nil, params: ["x"])
        l.add("DIAG_W", nil)
        l.add("DIAG_I", nil)
      end
    end

    it "round-trips its mixed severities into equal diagnostics" do
      expect(report.diagnostics.map(&:policy))
        .to eq(%w(error warning info))
      restored = described_class.from_json(report.to_json)
      expect(restored.diagnostics).to eq(report.diagnostics)
    end
  end

  it "writes valid JSON to <basename>.diagnostics.json" do
    Dir.mktmpdir do |dir|
      path = report.write(File.join(dir, "doc"))
      expect(path).to eq(File.join(dir, "doc.diagnostics.json"))
      parsed = JSON.parse(File.read(path))
      expect(parsed["document"]).to eq("doc")
      expect(parsed["diagnostics"].size).to eq(4)
      expect(described_class.from_json(File.read(path))).to eq(report)
    end
  end
end
