# frozen_string_literal: true

require "spec_helper"
require "nokogiri"

RSpec.describe Metanorma::Utils::Log do
  let(:messages) do
    { ERR_ONE: { error: "bad thing", category: "Style", severity: 1 },
      WARN_ONE: { error: "meh thing", category: "Style", severity: 2 } }
  end
  let(:log) { described_class.new(messages) }
  let(:xml) do
    Nokogiri::XML(<<~XML)
      <doc><clause id="a" anchor="A"/><clause id="b" anchor="B"/></doc>
    XML
  end
  let(:node) { xml.at("//clause[@id='b']") }

  before { allow(log).to receive(:warn) }

  it "add() builds a diagnostic with stage, anchor and line" do
    log.add(:ERR_ONE, node, stage: :lift)
    d = log.diagnostics.first
    expect(d).to be_a Metanorma::Diagnostic
    expect([d.rule_id, d.stage, d.node_anchor, d.node_id, d.policy])
      .to eq ["ERR_ONE", "lift", "B", "b", "error"]
    expect(d.source_span.line).to eq node.line
  end

  it "defaults the stage to validation" do
    log.add(:WARN_ONE, "x")
    expect(log.diagnostics.first.stage).to eq "validation"
    expect(log.diagnostics.first.policy).to eq "warning"
  end

  it "emit() adds a held diagnostic" do
    d = Metanorma::Diagnostic.new(rule_id: "X", stage: "parse",
                                  severity: 2, policy: "warning")
    log.emit(d)
    expect(log.diagnostics).to eq [d]
  end

  it "keeps the hash store for current readers" do
    log.add(:ERR_ONE, "x")
    expect(log.messages.size).to eq 1
  end

  it "leaves suppressed entries out" do
    log.suppression = double(action_for: { action: :off, reason: "r" })
    log.add(:ERR_ONE, "x")
    expect(log.diagnostics).to be_empty
    expect(log.suppressed_messages.size).to eq 1
  end

  it "carries reclassified severity through to policy" do
    log.suppression = double(action_for: { action: :reclassify,
                                           severity: 3, reason: "r" })
    log.add(:ERR_ONE, "x")
    d = log.diagnostics.first
    expect([d.severity, d.policy]).to eq [3, "info"]
  end

  it "leaves out entries in a suppressed location range" do
    log.suppress_log[:locations] = [{ from: "B", to: "B" }]
    log.add_error_ranges(xml)
    log.add(:ERR_ONE, node)
    log.add(:ERR_ONE, "x")
    expect(log.diagnostics.map(&:node_anchor)).to eq [nil]
  end
end
