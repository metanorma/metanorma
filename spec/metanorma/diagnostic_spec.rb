# frozen_string_literal: true

require "spec_helper"
require "json"
require "metanorma/diagnostic"

RSpec.describe Metanorma::Diagnostic do
  let(:root_cause) do
    described_class.new(
      rule_id: "STANDOC_11", stage: "parse", node_anchor: "_inner",
      node_id: "_c1",
      source_span: Metanorma::Diagnostic::SourceSpan.new(
        file: "inner.adoc", line: 3, column: 1,
      ),
      severity: 2, policy: "warning", message_ref: "msg.inner",
      message: "inner problem", remediation: "fix the inner thing",
      context: "<p>inner</p>"
    )
  end

  let(:middle_cause) do
    described_class.new(
      rule_id: "STANDOC_10", stage: "lift", node_anchor: "_mid",
      node_id: "_c2", severity: 3, policy: "info", message: "middle",
      causes: [root_cause]
    )
  end

  let(:diagnostic) do
    described_class.new(
      rule_id: "STANDOC_7", stage: "validation", node_anchor: "_sec1",
      node_id: "_a1b2",
      source_span: Metanorma::Diagnostic::SourceSpan.new(
        file: "doc.adoc", line: 42, column: 7,
      ),
      severity: 1, policy: "error", message_ref: "msg.standoc_7",
      message: "Unresolved cross-reference",
      remediation: "Define the anchor or fix the xref target",
      context: "<xref target='missing'/>",
      causes: [middle_cause, root_cause]
    )
  end

  describe "JSON round trip" do
    subject(:restored) { described_class.from_json(diagnostic.to_json) }

    let(:json) { JSON.parse(diagnostic.to_json) }

    let(:scalars) do
      { rule_id: "STANDOC_7", stage: "validation", node_anchor: "_sec1",
        node_id: "_a1b2", severity: 1, policy: "error",
        message_ref: "msg.standoc_7", message: "Unresolved cross-reference",
        remediation: "Define the anchor or fix the xref target",
        context: "<xref target='missing'/>" }
    end

    it "keeps every attribute" do
      expect(restored).to eq(diagnostic)
    end

    it "restores the scalar attributes" do
      expect(restored).to have_attributes(scalars)
    end

    it "restores the source span" do
      expect(restored.source_span)
        .to have_attributes(file: "doc.adoc", line: 42, column: 7)
    end

    it "keeps the nested cause chain" do
      expect(restored.causes).to eq([middle_cause, root_cause])
    end

    it "keeps the deepest cause intact" do
      expect(restored.causes.first.causes.first).to have_attributes(
        rule_id: "STANDOC_11", remediation: "fix the inner thing",
        source_span: root_cause.source_span
      )
    end

    it "serializes every attribute through the json mapping" do
      expect(json.keys).to contain_exactly(
        "rule_id", "stage", "node_anchor", "node_id", "source_span",
        "severity", "policy", "message_ref", "message", "remediation",
        "context", "causes"
      )
    end

    it "serializes the span as file, line and column" do
      expect(json["source_span"])
        .to eq("file" => "doc.adoc", "line" => 42, "column" => 7)
    end

    def round_trip(diagnostic)
      described_class.from_json(diagnostic.to_json)
    end

    it "keeps empty-string attributes as empty strings" do
      d = described_class.new(rule_id: "R", context: "", message: "",
                              remediation: "", message_ref: "")
      expect(round_trip(d)).to have_attributes(
        context: "", message: "", remediation: "", message_ref: "",
      )
    end

    it "keeps an empty span file as an empty string" do
      d = described_class.new(
        rule_id: "R",
        source_span: Metanorma::Diagnostic::SourceSpan.new(file: "", line: 1),
      )
      expect(round_trip(d).source_span.file).to eq("")
    end

    it "keeps an empty cause collection" do
      leaf = described_class.new(rule_id: "leaf", causes: [])
      top = described_class.new(rule_id: "top", causes: [leaf])
      expect(round_trip(top)).to eq(top)
    end

    it "still leaves unset attributes out" do
      expect(JSON.parse(described_class.new(rule_id: "R").to_json))
        .to eq("rule_id" => "R")
    end

    context "with a log entry that has no location" do
      def from_log
        log = Metanorma::Utils::Log.new(
          { DIAG_TEST: { category: "C", error: "abort %s", severity: 0 } },
        )
        allow(log).to receive(:warn)
        log.add("DIAG_TEST", nil, params: ["x"])
        described_class.from_log_entry(log.messages.first,
                                       stage: :validation)
      end

      it "carries the log's empty context" do
        expect(from_log.context).to eq("")
      end

      it "round-trips" do
        d = from_log
        expect(round_trip(d)).to eq(d)
      end
    end
  end

  describe ".from_log_entry" do
    def entry(severity)
      { error_id: "STANDOC_7", location: "ID _a1b2", severity: severity,
        error: "Unresolved cross-reference", context: "<xref/>",
        line: "000042", anchor: "_sec1", id: "_a1b2" }
    end

    { 0 => "error", 1 => "error", 2 => "warning", 3 => "info" }
      .each do |severity, policy|
      it "maps severity #{severity} to policy #{policy}" do
        d = described_class.from_log_entry(entry(severity),
                                           stage: :validation)
        expect(d).to have_attributes(severity: severity, policy: policy)
      end
    end

    let(:carried) do
      { rule_id: "STANDOC_7", stage: "validation",
        message: "Unresolved cross-reference", context: "<xref/>",
        node_anchor: "_sec1", node_id: "_a1b2",
        source_span: Metanorma::Diagnostic::SourceSpan.new(line: 42) }
    end

    it "carries the entry's fields over" do
      d = described_class.from_log_entry(entry(1), stage: "validation")
      expect(d).to have_attributes(carried)
    end

    it "leaves the span out when the log line is unknown" do
      d = described_class.from_log_entry(entry(2).merge(line: "000000"),
                                         stage: :parse)
      expect(d.source_span).to be_nil
    end

    def located(location)
      described_class.from_log_entry(
        entry(1).merge(location: location, line: "000000", anchor: nil,
                       id: nil),
        stage: :validation,
      )
    end

    it "takes the span line from an Asciidoctor location" do
      expect(located("Asciidoctor Line 000042").source_span)
        .to eq(Metanorma::Diagnostic::SourceSpan.new(line: 42))
    end

    it "takes the span line from an XML location" do
      expect(located("XML Line 000007").source_span)
        .to eq(Metanorma::Diagnostic::SourceSpan.new(line: 7))
    end

    it "takes the node anchor from an ID location without anchor or id" do
      expect(located("ID sec-intro").node_anchor).to eq("sec-intro")
    end

    it "prefers the entry's anchor over its ID location" do
      d = described_class.from_log_entry(entry(1), stage: :validation)
      expect(d.node_anchor).to eq("_sec1")
    end

    it "rejects a stage outside STAGES" do
      expect { described_class.from_log_entry(entry(1), stage: :render) }
        .to raise_error(ArgumentError, /render/)
    end
  end

  describe ".from_exception" do
    def raised(err)
      raise err
    rescue StandardError => e
      e
    end

    context "with an exception of an anonymous class" do
      let(:diagnostic) do
        described_class.from_exception(
          raised(Class.new(ArgumentError).new("anon boom")), stage: :parse
        )
      end

      it "names the rule after the nearest named ancestor class" do
        expect(diagnostic).to have_attributes(rule_id: "ArgumentError",
                                              message_ref: "ArgumentError")
      end
    end

    context "with a message that is not valid UTF-8" do
      let(:diagnostic) do
        message = (+"bad \xFF bytes").force_encoding("UTF-8")
        described_class.from_exception(raised(RuntimeError.new(message)),
                                       stage: :presentation)
      end

      it "keeps the message, with the bad bytes replaced" do
        expect(diagnostic.message).to eq "bad � bytes"
      end

      it "serializes to JSON" do
        expect(JSON.parse(diagnostic.to_json)["message"])
          .to eq "bad � bytes"
      end
    end

    context "with a binary-encoded message" do
      it "keeps the message as UTF-8" do
        message = (+"bad \xFF bytes").force_encoding("BINARY")
        d = described_class.from_exception(raised(RuntimeError.new(message)),
                                           stage: :parse)
        expect(JSON.parse(d.to_json)["message"]).to eq "bad � bytes"
      end
    end
  end
end
