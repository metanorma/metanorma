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
                                                          line: 2),
    )
  end
  let(:diagnostics) do
    span = Metanorma::Diagnostic::SourceSpan.new(file: "doc.adoc", line: 42,
                                                 column: 3)
    [
      Metanorma::Diagnostic.new(
        rule_id: "STANDOC_7", stage: "validation", policy: "error",
        severity: 1, message: "Bad xref", remediation: "Fix target",
        node_anchor: "_a", node_id: "_b", source_span: span, causes: [cause],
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
    expect(sarif["version"]).to eq("2.1.0")
    expect(sarif["runs"].size).to eq(1)
    expect(sarif["runs"][0]["tool"]["driver"]["name"]).to eq("metanorma")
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
    let(:result) { sarif["runs"][0]["results"][0] }

    it "carries rule id and message with remediation" do
      expect(result["ruleId"]).to eq("STANDOC_7")
      expect(result["message"]["text"]).to eq("Bad xref -- Fix target")
    end

    it "locates the file, line and column" do
      physical = result["locations"][0]["physicalLocation"]
      expect(physical["artifactLocation"]["uri"]).to eq("doc.adoc")
      expect(physical["region"])
        .to eq("startLine" => 42, "startColumn" => 3)
    end

    it "names the node anchor and id as logical locations" do
      names = result["locations"][0]["logicalLocations"]
        .map { |l| l["name"] }
      expect(names).to eq(%w(_a _b))
    end

    it "lists causes as related locations" do
      related = result["relatedLocations"][0]
      expect(related["message"]["text"]).to eq("Root cause")
      expect(related["physicalLocation"]["region"]["startLine"]).to eq(2)
    end
  end

  it "omits locations for a diagnostic with no position" do
    expect(sarif["runs"][0]["results"][1]).not_to have_key("locations")
  end
end
