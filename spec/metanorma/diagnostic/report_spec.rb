# frozen_string_literal: true

require "spec_helper"
require "json"
require "tmpdir"
require "fileutils"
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
  let(:log) { instance_double(Metanorma::Utils::Log, messages: entries) }
  let(:report) { described_class.from_log(log, document: "doc") }

  it "has one diagnostic per log entry with mapped policies" do
    expect(report.diagnostics.map(&:policy))
      .to eq(%w(error error warning info))
  end

  it "rejects a stage outside Diagnostic::STAGES" do
    expect { described_class.from_log(log, document: "doc", stage: :render) }
      .to raise_error(ArgumentError, /render/)
  end

  describe "JSON round trip" do
    let(:restored) { described_class.from_json(report.to_json) }

    it "restores the document name" do
      expect(restored.document).to eq("doc")
    end

    it "restores equal diagnostics" do
      expect(restored.diagnostics).to eq(report.diagnostics)
    end

    it "restores an equal report" do
      expect(restored).to eq(report)
    end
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

    let(:restored) { described_class.from_json(report.to_json) }

    it "maps its mixed severities to policies" do
      expect(report.diagnostics.map(&:policy))
        .to eq(%w(error warning info))
    end

    it "round-trips them into equal diagnostics" do
      expect(restored.diagnostics).to eq(report.diagnostics)
    end
  end

  describe "#write" do
    let(:dir) { Dir.mktmpdir }
    let(:path) { report.write(File.join(dir, "doc")) }

    after { FileUtils.remove_entry(dir) }

    it "writes to <basename>.diagnostics.json" do
      expect(path).to eq(File.join(dir, "doc.diagnostics.json"))
    end

    it "writes valid JSON holding every diagnostic" do
      expect(JSON.parse(File.read(path))["diagnostics"].size).to eq(4)
    end

    it "writes JSON that parses back into an equal report" do
      expect(described_class.from_json(File.read(path))).to eq(report)
    end
  end
end
