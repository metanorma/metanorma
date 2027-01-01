# frozen_string_literal: true

require "spec_helper"
require "json"
require "json_schemer"
require "metanorma/diagnostic/report"

RSpec.describe Metanorma::Diagnostic::Sarif do
  let(:schema_path) { File.join(__dir__, "../../fixtures/sarif-2.1.0.json") }
  let(:schemer) { JSONSchemer.schema(JSON.parse(File.read(schema_path))) }

  let(:cause) do
    Metanorma::Diagnostic.new(
      rule_id: "STANDOC_2", policy: "error", message: "Root cause",
      source_span: Metanorma::Diagnostic::SourceSpan.new(file: "inc.adoc",
                                                         line: 2)
    )
  end
  let(:diagnostics) do
    span = Metanorma::Diagnostic::SourceSpan.new(file: "doc.adoc", line: 42,
                                                 column: 3)
    [
      Metanorma::Diagnostic.new(
        rule_id: "STANDOC_7", stage: "validation", policy: "error",
        severity: 1, message: "Bad xref", remediation: "Fix target",
        node_anchor: "_a", node_id: "_b", source_span: span, causes: [cause]
      ),
      Metanorma::Diagnostic.new(rule_id: "STANDOC_9", policy: "warning",
                                message: "Odd"),
      Metanorma::Diagnostic.new(rule_id: "STANDOC_10", policy: "info",
                                message: "FYI"),
      Metanorma::Diagnostic.new(rule_id: "STANDOC_11", policy: "suppressed",
                                message: "Quiet"),
    ]
  end
  let(:sarif) do
    JSON.parse(described_class::Log.from_diagnostics(diagnostics).to_json)
  end

  it "validates against the SARIF 2.1.0 JSON schema" do
    expect(schemer.validate(sarif).map { |e| e["error"] }).to be_empty
  end

  it "validates an empty report" do
    empty = JSON.parse(described_class::Log.from_diagnostics([]).to_json)
    expect(schemer.valid?(empty)).to be(true)
  end

  it "declares version 2.1.0 and one run with the tool name" do
    tool = { "driver" => a_hash_including("name" => "metanorma") }
    expect(sarif).to include("version" => "2.1.0",
                             "runs" => [a_hash_including("tool" => tool)])
  end

  it "maps policies to SARIF levels" do
    expect(sarif["runs"][0]["results"].map { |r| r["level"] })
      .to eq(%w(error warning note none))
  end

  it "marks a suppressed result with an in-source suppression" do
    result = sarif["runs"][0]["results"][3]
    expect(result["suppressions"]).to eq([{ "kind" => "inSource" }])
  end

  describe "first result" do
    def result
      sarif["runs"][0]["results"][0]
    end

    it "carries rule id and message with remediation" do
      expect(result).to include(
        "ruleId" => "STANDOC_7",
        "message" => { "text" => "Bad xref -- Fix target" },
      )
    end

    it "locates the file, line and column" do
      expect(result["locations"][0]["physicalLocation"]).to eq(
        "artifactLocation" => { "uri" => "doc.adoc" },
        "region" => { "startLine" => 42, "startColumn" => 3 },
      )
    end

    it "names the node anchor and id as logical locations" do
      names = result["locations"][0]["logicalLocations"]
        .map { |l| l["name"] }
      expect(names).to eq(%w(_a _b))
    end

    it "lists causes as related locations" do
      region = a_hash_including("startLine" => 2)
      expect(result["relatedLocations"][0]).to include(
        "message" => { "text" => "Root cause" },
        "physicalLocation" => a_hash_including("region" => region),
      )
    end
  end

  # lutaml 0.12.36 wrote the integers of large models as strings.
  it "validates a report large enough for lutaml's native emitter" do
    log = described_class::Log.from_diagnostics(diagnostics * 20)
    expect(schemer.validate(JSON.parse(log.to_json)).to_a).to be_empty
  end

  it "omits locations for a diagnostic with no position" do
    expect(sarif["runs"][0]["results"][1]).not_to have_key("locations")
  end

  it "writes paths as URI references" do
    paths = ["dir/my doc#1.adoc", "/tmp/a b.adoc", "C:\\x\\y.adoc",
             "file:///z.adoc", ""]
    expect(paths.map { |p| Metanorma::Diagnostic::ArtifactUri.for(p) })
      .to eq(["dir/my%20doc%231.adoc", "file:///tmp/a%20b.adoc",
              "file:///C:/x/y.adoc", "file:///z.adoc", nil])
  end

  it "leaves out a line or column below 1" do
    span = Metanorma::Diagnostic::SourceSpan.new(file: "a", line: 4, column: 0)
    zero = Metanorma::Diagnostic.new(policy: "error", message: "m",
                                     source_span: span)
    log = JSON.parse(described_class::Log.from_diagnostics([zero]).to_json)
    expect(schemer.validate(log).to_a).to be_empty
  end

  # Utils::Log entries record a line but never a file.
  describe "a span with a line but no file" do
    def log_diag
      Metanorma::Diagnostic.from_log_entry(
        { error_id: "STANDOC_7", severity: 1, error: "Bad xref",
          context: "", line: "000042", location: "Asciidoctor Line 42" },
        stage: "validation",
      )
    end

    def empty_file_diag
      span = Metanorma::Diagnostic::SourceSpan.new(file: "", line: 3)
      Metanorma::Diagnostic.new(rule_id: "R", policy: "error",
                                message: "m", source_span: span)
    end

    def fileless_cause_diag
      span = Metanorma::Diagnostic::SourceSpan.new(line: 5)
      cause = Metanorma::Diagnostic.new(rule_id: "C", policy: "error",
                                        message: "c", source_span: span)
      Metanorma::Diagnostic.new(rule_id: "R", policy: "error",
                                message: "m", causes: [cause])
    end

    def render(diag)
      JSON.parse(Metanorma::Diagnostic::Report
        .new(document: "x", diagnostics: [diag]).render(:sarif))
    end

    def render_without_document(diag)
      JSON.parse(described_class::Log.from_diagnostics([diag]).to_json)
    end

    def schema_errors(sarif)
      schemer.validate(sarif).map { |e| e["error"] }
    end

    def first_result(sarif)
      sarif["runs"][0]["results"][0]
    end

    it "validates a log entry diagnostic against the schema" do
      expect(schema_errors(render(log_diag))).to be_empty
    end

    it "uses the report's document as the artifact" do
      physical = first_result(render(log_diag))["locations"][0]
      expect(physical["physicalLocation"]).to eq(
        "artifactLocation" => { "uri" => "x" },
        "region" => { "startLine" => 42 },
      )
    end

    it "validates a span whose file is empty" do
      expect(schema_errors(render(empty_file_diag))).to be_empty
    end

    it "uses the document for a span whose file is empty" do
      loc = first_result(render(empty_file_diag))["locations"][0]
      expect(loc["physicalLocation"]["artifactLocation"]).to eq("uri" => "x")
    end

    it "validates with no file and no document" do
      expect(schema_errors(render_without_document(log_diag))).to be_empty
    end

    it "omits locations with no file and no document" do
      expect(first_result(render_without_document(log_diag)))
        .not_to have_key("locations")
    end

    it "validates a file-less cause" do
      expect(schema_errors(render(fileless_cause_diag))).to be_empty
    end

    it "uses the document for a file-less cause" do
      related = first_result(render(fileless_cause_diag))["relatedLocations"]
      expect(related[0]["physicalLocation"]["artifactLocation"])
        .to eq("uri" => "x")
    end
  end
end
