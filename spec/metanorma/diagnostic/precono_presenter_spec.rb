# frozen_string_literal: true

require_relative "../../spec_helper"
require "metanorma/diagnostic/precono_presenter"

RSpec.describe Metanorma::Diagnostic::PreconoPresenter do
  let(:cause) do
    Metanorma::Diagnostic.new(
      rule_id: "rng:missing-required-attr", stage: "validation",
      severity: 2, policy: "warning", message: "missing attribute",
    )
  end

  let(:diagnostic) do
    Metanorma::Diagnostic.new(
      rule_id: "STANDOC_38", stage: "validation",
      node_anchor: "_sec1", node_id: "_a1b2",
      source_span: Metanorma::Diagnostic::SourceSpan.new(
        file: "doc.adoc", line: 42, column: 7,
      ),
      severity: 1, policy: "error", message_ref: "STANDOC_38",
      message: "Crossreference target UNDEFINED_REF is undefined",
      remediation: "Define the anchor or fix the xref target",
      context: "<xref target='UNDEFINED_REF'/>",
      channel: "standoc",
      causes: [cause],
    )
  end

  let(:presented) { described_class.present(diagnostic) }

  it "presents the finding as a Precono::Diagnostic" do
    expect(presented).to be_a(Precono::Diagnostic)
    expect(presented.code).to eq "STANDOC_38"
    expect(presented.severity).to eq "error"
    expect(presented.message)
      .to eq "Crossreference target UNDEFINED_REF is undefined"
    expect(presented.source).to eq "metanorma"
  end

  it "maps the source span and node to a Precono 0.2 Location" do
    location = presented.location
    expect(location).to be_a(Precono::Location)
    expect(location.artifact).to eq "doc.adoc"
    expect(location.pointer).to eq "_sec1"
    expect(location.pointer_scheme).to eq "element-id"
    expect(location.range.start).to have_attributes(line: 42, column: 7)
    expect(location.range.end).to have_attributes(line: 42, column: 7)
  end

  it "serialises the location in the schema 0.2 shape" do
    expect(presented.location.to_h).to eq(
      "artifact" => "doc.adoc",
      "range" => {
        "start" => { "line" => 42, "column" => 7 },
        "end" => { "line" => 42, "column" => 7 },
      },
      "pointer" => "_sec1",
      "pointer_scheme" => "element-id",
    )
  end

  it "maps the remediation to notes" do
    expect(presented.notes).to eq ["Define the anchor or fix the xref target"]
  end

  it "maps causes to related diagnostics" do
    related = presented.related.first
    expect(presented.related.length).to eq 1
    expect(related).to be_a(Precono::RelatedDiagnostic)
    expect(related.code).to eq "RNG_MISSING_REQUIRED_ATTR"
    expect(related.message).to eq "missing attribute"
  end

  it "carries the stage, rule id, policy, ref and channel as metadata" do
    expect(presented.metadata).to include(
      "metanorma.stage" => "validation",
      "metanorma.rule_id" => "STANDOC_38",
      "metanorma.policy" => "error",
      "metanorma.message_ref" => "STANDOC_38",
      "metanorma.channel" => "standoc",
    )
  end

  it "is frozen and Ractor-shareable" do
    expect(presented).to be_frozen
    expect(Ractor.shareable?(presented)).to be(true)
    expect(Ractor.shareable?(presented.location)).to be(true)
    expect(Ractor.shareable?(presented.related)).to be(true)
    expect(Ractor.shareable?(presented.metadata)).to be(true)
  end

  it "validates against the metanorma profile registry" do
    violations = Precono.validate_with_registry(
      "diagnostic", presented.to_h, [Metanorma.precono_profile],
    )
    expect(violations).to be_empty
  end

  describe "code normalisation" do
    def code_for(rule_id)
      Metanorma::Diagnostic.new(rule_id: rule_id, severity: 1,
                                policy: "error", message: "x")
        .then { |d| described_class.present(d).code }
    end

    it "keeps existing validator codes unchanged" do
      expect(code_for("STANDOC_38")).to eq "STANDOC_38"
      expect(code_for("ISO_69")).to eq "ISO_69"
      expect(code_for("GB_1234")).to eq "GB_1234"
    end

    it "normalises dotted catalog codes" do
      expect(code_for("standoc.style.table-title"))
        .to eq "STANDOC_STYLE_TABLE_TITLE"
    end

    it "normalises rng rule ids" do
      expect(code_for("rng:missing-required-attr"))
        .to eq "RNG_MISSING_REQUIRED_ATTR"
    end

    it "prefixes non-namespaced class names with METANORMA_" do
      expect(code_for("RuntimeError")).to eq "METANORMA_RUNTIMEERROR"
    end
  end

  it "maps a suppressed policy to status suppressed and hint severity" do
    suppressed = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_1", stage: "validation", severity: 2,
      policy: "suppressed", message: "suppressed finding",
    )
    presented = described_class.present(suppressed)
    expect(presented.status).to eq "suppressed"
    expect(presented.severity).to eq "hint"
  end

  it "falls back to the numeric severity when policy is absent" do
    warning = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_2", stage: "validation", severity: 2, message: "warn",
    )
    expect(described_class.present(warning).severity).to eq "warning"
  end

  it "omits the location when there is no position" do
    bare = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_1", stage: "validation", severity: 0,
      policy: "error", message: "bare",
    )
    expect(described_class.present(bare).location).to be_nil
  end

  def presented_location(file: nil, line: nil, column: nil, anchor: nil,
    node_id: nil)
    diagnostic = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_1", stage: "validation", severity: 1,
      policy: "error", message: "msg", node_anchor: anchor, node_id: node_id,
      source_span: Metanorma::Diagnostic::SourceSpan.new(
        file: file, line: line, column: column,
      ),
    )
    described_class.present(diagnostic).location
  end

  it "maps a line-only span to a point range without a column" do
    location = presented_location(file: "doc.adoc", line: 12)
    expect(location.range.start.to_h).to eq("line" => 12)
    expect(location.range.end.to_h).to eq("line" => 12)
  end

  it "maps a column-only span to a point range without a line" do
    location = presented_location(file: "doc.adoc", column: 3)
    expect(location.range.start.to_h).to eq("column" => 3)
    expect(location.range.end.to_h).to eq("column" => 3)
  end

  it "maps a span with only a file to an artifact and no range" do
    location = presented_location(file: "sources/doc.adoc")
    expect(location.artifact).to eq "sources/doc.adoc"
    expect(location.range).to be_nil
  end

  it "maps a node anchor without a span to a pointer only" do
    location = presented_location(anchor: "_sec2")
    expect(location.artifact).to be_nil
    expect(location.range).to be_nil
    expect(location.pointer).to eq "_sec2"
    expect(location.pointer_scheme).to eq "element-id"
  end

  it "omits the location when neither a span nor a node is known" do
    expect(presented_location).to be_nil
  end

  it "uses the element id when no anchor is present" do
    with_id = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_2", stage: "validation", node_id: "_id1",
      severity: 1, policy: "error", message: "msg",
    )
    expect(described_class.present(with_id).location)
      .to have_attributes(pointer: "_id1", pointer_scheme: "element-id",
                          artifact: nil, range: nil)
  end

  it "replaces invalid UTF-8 in messages" do
    bad = Metanorma::Diagnostic.new(
      rule_id: "STANDOC_2", stage: "validation", severity: 1,
      policy: "error", message: (+"bad \xFF bytes").force_encoding("UTF-8"),
    )
    expect(described_class.present(bad).message).to be_valid_encoding
  end

  describe ".present_all" do
    it "returns a frozen array of Precono::Diagnostic values" do
      result = described_class.present_all([diagnostic])
      expect(result).to be_frozen
      expect(result).to all(be_a(Precono::Diagnostic))
      expect(Ractor.shareable?(result)).to be(true)
    end

    it "returns a frozen empty array for no diagnostics" do
      result = described_class.present_all([])
      expect(result).to eq []
      expect(result).to be_frozen
    end
  end
end
