# frozen_string_literal: true

require "spec_helper"
require "nokogiri"

# The path is the one the card names; Log's other specs live outside
# spec/metanorma/utils as well.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Utils::Log do
  # rubocop:enable RSpec/SpecFilePathFormat
  subject(:log) { described_class.new(messages) }

  let(:messages) do
    { ERR_ONE: { error: "bad thing", category: "Style", severity: 1 },
      WARN_ONE: { error: "meh thing", category: "Style", severity: 2 } }
  end
  let(:xml) do
    Nokogiri::XML(<<~XML)
      <doc><clause id="a" anchor="A"/><clause id="b" anchor="B"/></doc>
    XML
  end
  let(:node) { xml.at("//clause[@id='b']") }

  def suppression(severity)
    Metanorma::Standoc::Validate::Suppression::Config.from_yaml_string(
      "rules:\n  ERR_ONE:\n    severity: #{severity}\n",
    )
  end

  # Log#add warns on stderr; keep that noise out of the spec output.
  before { allow($stderr).to receive(:write) }

  describe "#add" do
    let(:expected) do
      { rule_id: "ERR_ONE", stage: "lift", node_anchor: "B", node_id: "b",
        severity: 1, policy: "error", message: "bad thing" }
    end

    it "builds a diagnostic with stage, anchor and node id" do
      log.add(:ERR_ONE, node, stage: :lift)
      expect(log.diagnostics.first).to be_a(Metanorma::Diagnostic)
        .and have_attributes(expected)
    end

    it "carries the node's line into the source span" do
      log.add(:ERR_ONE, node, stage: :lift)
      expect(log.diagnostics.first.source_span.line).to eq node.line
    end

    it "defaults the stage to validation" do
      log.add(:WARN_ONE, "x")
      expect(log.diagnostics.first)
        .to have_attributes(stage: "validation", policy: "warning")
    end

    it "keeps the hash store for current readers" do
      log.add(:ERR_ONE, "x")
      expect(log.messages.map { |m| m[:error_id] }).to eq [:ERR_ONE]
    end
  end

  describe "#emit" do
    it "adds a held diagnostic to #diagnostics" do
      d = Metanorma::Diagnostic.new(rule_id: "X", stage: "parse",
                                    severity: 2, policy: "warning")
      log.emit(d)
      expect(log.diagnostics).to eq [d]
    end

    it "keeps emitted and added diagnostics in order" do
      d = Metanorma::Diagnostic.new(rule_id: "X", stage: "parse")
      log.emit(d)
      log.add(:WARN_ONE, "x", stage: :presentation)
      expect(log.diagnostics.map(&:stage)).to eq %w(parse presentation)
    end
  end

  describe "suppression" do
    it "leaves out entries the suppression hook turns off" do
      log.suppression = suppression("off")
      log.add(:ERR_ONE, "x")
      expect(log.diagnostics).to be_empty
    end

    it "still audits the entries it leaves out" do
      log.suppression = suppression("off")
      log.add(:ERR_ONE, "x")
      expect(log.suppressed_messages.size).to eq 1
    end

    it "leaves out entries filtered by error id" do
      log.suppress_log[:error_ids] = ["ERR_ONE"]
      log.add(:ERR_ONE, "x")
      expect(log.diagnostics).to be_empty
    end

    it "carries reclassified severity through to policy" do
      log.suppression = suppression("info")
      log.add(:ERR_ONE, "x")
      expect(log.diagnostics.first)
        .to have_attributes(severity: 3, policy: "info")
    end

    it "leaves out entries in a suppressed location range" do
      log.suppress_log[:locations] = [{ from: "B", to: "B" }]
      log.add_error_ranges(xml)
      log.add(:ERR_ONE, node)
      log.add(:ERR_ONE, "x")
      expect(log.diagnostics.map(&:node_anchor)).to eq [nil]
    end

    def spy_anchor_ranges
      allow(Metanorma::Utils::AnchorRanges).to receive(:new)
        .and_call_original
    end

    def location_filtered_log
      log.suppress_log[:locations] = [{ from: "B", to: "B" }]
      log.add_error_ranges(xml)
      log.add(:ERR_ONE, node)
      log
    end

    it "does not build anchor ranges without location suppression" do
      spy_anchor_ranges
      log.add_error_ranges(xml)
      log.add(:ERR_ONE, node)
      log.diagnostics
      expect(Metanorma::Utils::AnchorRanges).not_to have_received(:new)
    end

    it "builds anchor ranges once on the first filtered diagnostic" do
      spy_anchor_ranges
      location_filtered_log
      log.diagnostics
      log.diagnostics
      expect(Metanorma::Utils::AnchorRanges).to have_received(:new).once
    end

    it "keeps location filtering in step with filter_locations" do
      log.suppress_log[:locations] = [{ from: "B", to: "B" }]
      log.add_error_ranges(xml)
      log.add(:ERR_ONE, "ID B")
      log.filter_locations
      expect([log.messages.size, log.diagnostics.size]).to eq [1, 1]
    end

    it "filters an emitted diagnostic by its node anchor" do
      log.suppress_log[:locations] = [{ from: "B", to: "B" }]
      log.add_error_ranges(xml)
      log.emit(Metanorma::Diagnostic.new(rule_id: "X", stage: "parse",
                                         node_anchor: "B"))
      expect(log.diagnostics).to be_empty
    end
  end

  describe "suppression of emitted diagnostics" do
    def emitted(rule_id = "ERR_ONE", severity: 1)
      Metanorma::Diagnostic.new(rule_id: rule_id, stage: "parse",
                                severity: severity, policy: "error",
                                message: "bad thing")
    end

    it "leaves out a diagnostic whose rule is filtered by error id" do
      log.suppress_log[:error_ids] = ["ERR_ONE"]
      log.emit(emitted)
      expect(log.diagnostics).to be_empty
    end

    it "leaves out a diagnostic below the severity threshold" do
      log.suppress_log[:severity] = 2
      log.emit(emitted("X", severity: 2))
      expect(log.diagnostics).to be_empty
    end

    it "leaves out a diagnostic the suppression hook turns off" do
      log.suppression = suppression("off")
      log.emit(emitted)
      expect(log.diagnostics).to be_empty
    end

    it "audits a diagnostic the suppression hook turns off" do
      log.suppression = suppression("off")
      log.add(:ERR_ONE, "x")
      log.emit(emitted)
      expect(log.suppressed_messages.map { |e| e[:error_id] })
        .to eq [:ERR_ONE, "ERR_ONE"]
    end

    it "audits it in the shape #add uses" do
      log.suppression = suppression("off")
      log.emit(emitted)
      expect(log.suppressed_messages.first)
        .to include(error: "bad thing", severity: 1, original_severity: 1,
                    line: "000000", anchor: nil, id: nil)
    end

    it "carries a reclassified severity through to policy" do
      log.suppression = suppression("info")
      log.emit(emitted)
      expect(log.diagnostics.first)
        .to have_attributes(severity: 3, policy: "info")
    end
  end

  describe "an unknown stage" do
    it "raises" do
      expect { log.add(:ERR_ONE, "x", stage: :bogus) }
        .to raise_error(ArgumentError, /stage is `bogus`/)
    end

    def add_with_unknown_stage
      log.add(:ERR_ONE, "x", stage: :bogus)
    rescue ArgumentError
      nil
    end

    it "records nothing before it raises" do
      add_with_unknown_stage
      expect([log.messages, log.diagnostics]).to eq [[], []]
    end
  end
end
