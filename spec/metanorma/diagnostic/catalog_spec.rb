# frozen_string_literal: true

require "spec_helper"
require "metanorma/generic"
require "metanorma/parity/diagnostic_diff"

RSpec.describe Metanorma::Diagnostic::Catalog do
  let(:messages) do
    Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES
      .merge(Metanorma::Generic::Converter::GENERIC_LOG_MESSAGES)
  end
  let(:log) { Metanorma::Utils::Log.new(messages) }
  let(:node) { Nokogiri::XML('<sourcecode id="n" anchor="A"/>').root }
  let(:baseline) { report.new(document: "doc", diagnostics: [mismatch]) }

  def report
    Metanorma::Diagnostic::Report
  end

  def code
    "standoc.callouts.count"
  end

  def counts
    { callouts: 2, annotations: 1 }
  end

  def mismatch
    log.add(code, node, display: false, params: counts)
  end

  it "retains separate designation removals on the same term" do
    log.add("STANDOC_21", node, display: false, params: ["alpha"])
    log.add("STANDOC_21", node, display: false, params: ["beta"])
    expect(log.diagnostics.map(&:message))
      .to match([a_string_ending_with("alpha"), a_string_ending_with("beta")])
  end

  it "applies a namespaced location filter to the report, gate and HTML" do
    log.suppress_log[:locations] = [{ from: "A", error_ids: [code] }]
    log.add_error_ranges(node.document)
    mismatch
    log.filter_locations
    expect([log.diagnostics, log.gate_failures, log.messages]).to all(be_empty)
  end

  def category_suppression
    Metanorma::Standoc::Validate::Suppression::Config
      .from_yaml_string(<<~YAML)
        rules:
          GENERIC_2:
            severity: escalate
        category_rules:
          category:
            Document Attributes:
              severity: off
      YAML
  end

  it "escalates the message id before applying category suppression" do
    log.suppression = category_suppression
    log.add("generic.status", node, display: false, params: { stage: "draft" })
    expect(log.gate_failures.map(&:rule_id)).to eq(["generic.status"])
  end

  it "preserves typed slots and wording in the JSON stream" do
    finding = report.from_json(baseline.to_json).diagnostics.first
    expect(finding).to have_attributes(expected)
  end

  def expected
    {
      rule_id: code, message_ref: "STANDOC_47", node_anchor: "A",
      channel: "standoc", severity: 0, policy: "error",
      params: { "callouts" => 2, "annotations" => 1 },
      message: "mismatch of callouts (2) and annotations (1)"
    }
  end

  it "rejects a string count before recording anything" do
    expect { log.add(code, node, params: counts.merge(callouts: "2")) }
      .to raise_error(ArgumentError, /callouts/)
  end

  context "with publisher wording" do
    let(:build) { report.from_log(localized, document: "doc") }

    def localized
      @localized ||= Metanorma::Utils::Log.new(messages)
    end

    def translation
      "{annotations} annotation pour {callouts} renvois"
    end

    before do
      log.catalog.overlay(code => { "citation" => "Publisher guide §4.1" })
      localized.catalog.overlay(code => {
                                  "translations" => { "fr" => translation },
                                  "citation" => "Publisher guide §4.1",
                                })
      localized.catalog.language = "fr"
      localized.add(code, node, display: false, params: counts)
    end

    it "preserves the citation and supports reordered slots" do
      expect(build.diagnostics.first).to have_attributes(
        message: "1 annotation pour 2 renvois",
        citation: "Publisher guide §4.1",
      )
    end

    it "keeps stream parity across translations" do
      diff = Metanorma::Parity::DiagnosticDiff.new(baseline, build).diff
      expect(diff).to be_empty
    end
  end

  context "with a flavor suppression and a taste catalog" do
    let(:root) { Dir.mktmpdir }

    def load_layers(document = "")
      converter = Metanorma::Standoc::Converter.new("standoc", {})
      converter.log = log
      input = Asciidoctor.load("= Test\n:taste: sample\n#{document}\n")
      converter.init_diagnostic_catalog(input)
      converter.init_suppression(input)
    end

    def policy_file(name, file, yaml)
      dir = File.join(root, "lib", "metanorma", name, "validation_policy")
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, file), yaml)
    end

    after { FileUtils.remove_entry(root) }

    before do
      allow(Metanorma::Core::GemDirs).to receive(:dir).and_return(root)
      policy_file("standoc", "metanorma.yml",
                  "rules:\n  #{code}:\n    severity: off\n")
      policy_file("sample", "messages.yml",
                  "#{code}:\n  severity: 2\n  policy: error\n")
    end

    it "gates on the taste error even when the flavor turns the rule off" do
      load_layers
      mismatch
      expect(log.gate_failures.map(&:rule_id)).to eq([code])
    end

    it "keeps flavor suppression under a wording-only overlay" do
      policy_file("sample", "messages.yml", "#{code}:\n  error: local text\n")
      load_layers
      expect(mismatch).to be_nil
    end

    it "allows a document warning above the taste catalog" do
      load_layers(":validation-warning: #{code}")
      expect(mismatch).to have_attributes(policy: "warning", severity: 2)
    end
  end

  context "with publisher and taste overlays" do
    before do
      log.catalog.overlay(code => { "severity" => 2 })
      log.catalog.overlay(code => { "policy" => "error" })
    end

    it "retains publisher severity under the taste policy" do
      expect(mismatch).to have_attributes(severity: 2, policy: "error")
    end

    it "applies document severity last" do
      log.suppression = Metanorma::Standoc::Validate::Suppression::Config
        .from_yaml_string("rules:\n  #{code}:\n    severity: info\n")
      expect(mismatch).to have_attributes(severity: 3, policy: "info")
    end
  end

  context "when channels overlap" do
    let(:first) { mismatch }

    before do
      second = first.dup
      second.channel = "schema"
      second.severity = 2
      second.policy = "warning"
      log.emit(second, display: false)
      log.add("generic.status", node, display: false,
                                      params: { stage: "draft" })
    end

    it "gates on the strictest policy" do
      expect(log.gate_failures).to eq([first])
    end

    it "merges channels by code and anchor" do
      sections = report.from_log(log, document: "doc").by_namespace
      expect(sections.transform_values(&:size))
        .to eq("standoc" => 1, "generic" => 1)
    end
  end
end
