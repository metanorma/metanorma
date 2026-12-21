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
  end
end
