# frozen_string_literal: true

require "spec_helper"
require "json"
require "tmpdir"
require "metanorma/diagnostic/report"

RSpec.describe Metanorma::Diagnostic::Lsp do
  def span(**attrs)
    Metanorma::Diagnostic::SourceSpan.new(**attrs)
  end

  let(:cause) do
    Metanorma::Diagnostic.new(
      rule_id: "STANDOC_2", policy: "error", message: "Root cause",
      source_span: span(file: "inc.adoc", line: 2, column: 1)
    )
  end
  let(:diagnostics) do
    [
      Metanorma::Diagnostic.new(
        rule_id: "STANDOC_7", policy: "error", message: "Bad xref",
        source_span: span(file: "doc.adoc", line: 42, column: 5),
        causes: [cause, Metanorma::Diagnostic.new(message: "No span")]
      ),
      Metanorma::Diagnostic.new(rule_id: "W", policy: "warning",
                                message: "Odd"),
      Metanorma::Diagnostic.new(rule_id: "I", policy: "info",
                                message: "FYI"),
      Metanorma::Diagnostic.new(rule_id: "S", policy: "suppressed",
                                message: "Quiet"),
    ]
  end
  let(:lsp) { JSON.parse(described_class.to_json(diagnostics)) }

  it "converts one-based line and column to zero-based positions" do
    expect(lsp[0]["range"]).to eq(
      "start" => { "line" => 41, "character" => 4 },
      "end" => { "line" => 41, "character" => 4 },
    )
  end

  it "starts at line 0, character 0 when the position is unknown" do
    expect(lsp[1]["range"]["start"]).to eq("line" => 0, "character" => 0)
  end

  it "keeps a known line with an unknown column at character 0" do
    d = Metanorma::Diagnostic.new(policy: "error", message: "m",
                                  source_span: span(line: 1))
    start = JSON.parse(described_class.to_json([d]))[0]["range"]["start"]
    expect(start).to eq("line" => 0, "character" => 0)
  end

  # lutaml 0.12.36 wrote the integers of large models as strings.
  it "writes numeric positions in a large report" do
    entries = JSON.parse(described_class.to_json(diagnostics * 20))
    lines = entries.map { |d| d["range"]["start"]["line"] }
    expect(lines).to all(be_an(Integer))
  end

  it "maps policies to severities 1-4" do
    expect(lsp.map { |d| d["severity"] }).to eq([1, 2, 3, 4])
  end

  it "carries code, source and message" do
    expect(lsp[0]).to include("code" => "STANDOC_7", "source" => "metanorma",
                              "message" => "Bad xref")
  end

  describe "relatedInformation" do
    let(:related) { lsp[0]["relatedInformation"] }

    it "has one entry per cause" do
      expect(related.map { |r| r["message"] }).to eq(["Root cause", "No span"])
    end

    it "gives the cause its own zero-based location" do
      expect(related[0]["location"]).to eq(
        "uri" => "inc.adoc",
        "range" => { "start" => { "line" => 1, "character" => 0 },
                     "end" => { "line" => 1, "character" => 0 } },
      )
    end

    it "falls back to the parent's file for a cause without a span" do
      expect(related[1]["location"]["uri"]).to eq("doc.adoc")
    end
  end

  describe "a cause with no file to name" do
    let(:diagnostic) do
      Metanorma::Diagnostic.new(
        policy: "error", message: "Bad xref",
        causes: [Metanorma::Diagnostic.new(message: "Root cause")]
      )
    end

    it "keeps the cause in the message, with no empty URI" do
      entry = JSON.parse(described_class.to_json([diagnostic]))[0]
      expect([entry["message"], entry["relatedInformation"]])
        .to eq(["Bad xref -- Root cause", nil])
    end

    it "names the source file given to the report" do
      report = Metanorma::Diagnostic::Report.new(document: "doc",
                                                 diagnostics: [diagnostic])
      entry = JSON.parse(report.render(:lsp, source: "my doc.adoc"))[0]
      expect(entry["relatedInformation"][0]["location"]["uri"])
        .to eq("my%20doc.adoc")
    end
  end

  it "omits relatedInformation when there are no causes" do
    expect(lsp[1]).not_to have_key("relatedInformation")
  end

  describe "Report format switch" do
    let(:report) do
      Metanorma::Diagnostic::Report.new(document: "doc",
                                        diagnostics: diagnostics)
    end

    it "renders json by default" do
      expect(JSON.parse(report.render)).to have_key("document")
    end

    it "renders sarif on request" do
      expect(JSON.parse(report.render(:sarif))["version"]).to eq("2.1.0")
    end

    it "renders lsp on request" do
      expect(JSON.parse(report.render(:lsp))).to be_an(Array)
    end

    it "rejects an unknown format" do
      expect { report.render(:xml) }.to raise_error(ArgumentError, /xml/)
    end

    # Basenames of the files written for each format that exist on disk.
    def written_files
      Dir.mktmpdir do |dir|
        paths = %i(json sarif lsp).map do |f|
          report.write(File.join(dir, "doc"), format: f)
        end
        paths.select { |p| File.exist?(p) }.map { |p| File.basename(p) }
      end
    end

    it "writes each format to its own file" do
      expect(written_files).to eq(%w(doc.diagnostics.json doc.diagnostics.sarif
                                     doc.diagnostics.lsp.json))
    end
  end
end
