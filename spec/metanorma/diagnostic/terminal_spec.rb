# frozen_string_literal: true

require "spec_helper"
require "metanorma/diagnostic/terminal"
require "metanorma/diagnostic/report"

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

  context "with diagnostics that have no stage" do
    let(:diagnostics) do
      [diag(rule_id: "X", policy: "error", message: "nostage"),
       diag(rule_id: "Y", stage: "parse", policy: "warning", message: "p")]
    end

    let(:golden) do
      <<~OUT
        parse:
          [warning] Y - p
        unknown:
          [error] X - nostage
        1 error, 1 warning
      OUT
    end

    it "groups them under a named stage after the known stages" do
      expect(described_class.new(diagnostics).to_s).to eq(golden)
    end
  end

  context "with a stage outside Diagnostic::STAGES" do
    let(:diagnostics) do
      [diag(rule_id: "X", policy: "error", message: "nostage"),
       diag(rule_id: "S", stage: "bogus", policy: "error", message: "b"),
       diag(rule_id: "T", stage: "parse", policy: "warning", message: "p")]
    end

    let(:golden) do
      <<~OUT
        parse:
          [warning] T - p
        bogus:
          [error] S - b
        unknown:
          [error] X - nostage
        2 errors, 1 warning
      OUT
    end

    it "groups it after the known stages, before the unknown stage" do
      expect(described_class.new(diagnostics).to_s).to eq(golden)
    end
  end

  context "with a multi-line message or remediation" do
    let(:diagnostics) do
      [diag(rule_id: "R", stage: "validation", policy: "error",
            message: "Missing anchor:\nISO 1234",
            remediation: "Add the anchor\r\n  or drop the ref\n")]
    end

    let(:golden) do
      <<~OUT
        validation:
          [error] R - Missing anchor: ISO 1234 -- Add the anchor or drop the ref
        1 error, 0 warnings
      OUT
    end

    it "keeps each diagnostic on one line" do
      expect(described_class.new(diagnostics).to_s).to eq(golden)
    end
  end

  context "with the real STANDOC_10 message template" do
    let(:diagnostics) do
      log = Metanorma::Utils::Log.new(
        Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES,
      )
      allow(log).to receive(:warn)
      log.add("STANDOC_10", "ID ref1", params: ["ISO 1234"])
      Metanorma::Diagnostic::Report.from_log(log, document: "d").diagnostics
    end

    it "prints the diagnostic on one indented line" do
      expect(described_class.new(diagnostics).to_s.lines.map(&:chomp))
        .to eq(["validation:",
                "  [error] STANDOC_10 ID ref1 The following reference " \
                "is missing an anchor: ISO 1234",
                "1 error, 0 warnings"])
    end
  end

  describe "location column" do
    def line_for(**attrs)
      described_class.new([diag(rule_id: "R", stage: "validation",
                                policy: "error", message: "M", **attrs)])
        .to_s.lines[1].strip
    end

    def span(**attrs)
      Metanorma::Diagnostic::SourceSpan.new(**attrs)
    end

    it "names the node anchor as err.html does" do
      expect(line_for(node_anchor: "sec-intro", node_id: "_c1"))
        .to eq("[error] R ID sec-intro M")
    end

    it "falls back to the node id when there is no anchor" do
      expect(line_for(node_id: "_c1")).to eq("[error] R ID _c1 M")
    end

    it "qualifies a file-less line with the node" do
      expect(line_for(node_anchor: "sec-intro", source_span: span(line: 1)))
        .to eq("[error] R ID sec-intro:1 M")
    end

    it "labels a bare line without file or node" do
      expect(line_for(source_span: span(line: 7))).to eq("[error] R line 7 M")
    end

    it "does not print a column-only span as a line" do
      expect(line_for(source_span: span(column: 3))).to eq("[error] R - M")
    end

    it "drops a column-only span next to a file" do
      expect(line_for(source_span: span(file: "d.adoc", column: 3)))
        .to eq("[error] R d.adoc M")
    end

    it "keeps file and line and adds the node" do
      expect(line_for(node_anchor: "a", source_span: span(file: "d.adoc",
                                                          line: 3)))
        .to eq("[error] R d.adoc:3 (ID a) M")
    end
  end

  context "with a real Log entry raised on an XML node" do
    let(:diagnostics) do
      log = Metanorma::Utils::Log.new(
        { E: { category: "C", error: "Unresolved xref", severity: 1 } },
      )
      allow(log).to receive(:warn)
      xml = Nokogiri::XML(<<~XML)
        <root><clause id="_c1" anchor="sec-intro"><p>x</p></clause></root>
      XML
      log.add("E", xml.at("//p"))
      log.messages.map { |e| Metanorma::Diagnostic.from_log_entry(e, stage: :validation) }
    end

    it "shows the anchor the log recorded, not a bare XML line" do
      expect(described_class.new(diagnostics).to_s.lines[1].strip)
        .to eq("[error] E ID sec-intro:1 Unresolved xref")
    end
  end

  context "with real Log entries whose position is only in their location" do
    let(:log) do
      Metanorma::Utils::Log.new(
        { E: { category: "C", error: "Bad thing", severity: 1 } },
      ).tap { |l| allow(l).to receive(:warn) }
    end

    def line_for_loc(loc)
      log.add("E", loc)
      d = Metanorma::Diagnostic.from_log_entry(log.messages.last,
                                               stage: :validation)
      described_class.new([d]).to_s.lines[1].strip
    end

    it "shows the line of a string Asciidoctor location" do
      expect(line_for_loc("Asciidoctor Line 000042"))
        .to eq("[error] E line 42 Bad thing")
    end

    it "shows the line of an Asciidoctor node" do
      node = Struct.new(:lineno, :parent).new("17", nil)
      expect(line_for_loc(node)).to eq("[error] E line 17 Bad thing")
    end

    it "shows the id of an Asciidoctor node" do
      node = Struct.new(:id, :parent).new("sec-intro", nil)
      expect(line_for_loc(node)).to eq("[error] E ID sec-intro Bad thing")
    end
  end
end
