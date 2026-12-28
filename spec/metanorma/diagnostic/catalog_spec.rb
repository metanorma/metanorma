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

  def baseline
    report.new(document: "doc", diagnostics: [mismatch])
  end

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

  def policy_file(name, file, yaml)
    dir = File.join(root, "lib", "metanorma", name, "validation_policy")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, file), yaml)
  end

  context "with an invocation configuration" do
    let(:root) { Dir.mktmpdir }
    let(:converter) { Metanorma::Standoc::Converter.new("standoc", {}) }
    let(:log) { converter.log }

    def figure
      "standoc.style.figure-title"
    end

    after { FileUtils.remove_entry(root) }

    def configure(attributes, rule = figure)
      path = File.join(root, "invocation.yml")
      File.write(path, "rules:\n  #{rule}:\n    severity: escalate\n")
      input = Asciidoctor.load("= Test\n#{attributes}\n",
                               validation_config: path)
      converter.init_log(input)
      converter.init_suppression(input)
    end

    def emit_titles
      log.add_error_ranges(node.document)
      log.add(figure, node, display: false)
      log.add("standoc.style.table-title", node, display: false)
      log.filter_locations
    end

    { "error-ids" => "STANDOC_48", "category" => "Style", "severity" => "2",
      "error-regex" => "should have title", "error-loc" => '{"from":"A"}' }
      .each do |filter, value|
      it "overrides log-filter-#{filter} only for the escalated rule" do
        configure(":log-filter-#{filter}: #{value}")
        emit_titles
        expect(log.diagnostics.select { |d| d.node_anchor == "A" }).to match([
          have_attributes(rule_id: figure, policy: "error", severity: 2),
        ])
      end
    end

    it "gates a figure even when its exact code is filtered" do
      configure(":log-filter-error-ids: #{figure}")
      emit_titles
      expect(log.gate_failures.map(&:rule_id)).to eq([figure])
    end

    it "also honors invocation policy for a legacy log entry" do
      configure(":log-filter-error-ids: STANDOC_48", "STANDOC_48")
      log.add("STANDOC_48", node, display: false, params: ["custom style"])
      expect(log.gate_failures.map(&:rule_id)).to eq(["STANDOC_48"])
    end

    context "with a Generic converter" do
      let(:converter) { Metanorma::Generic::Converter.new("generic", {}) }

      before do
        allow(Metanorma::Core::GemDirs).to receive(:dir).and_return(nil)
        allow(Metanorma::Core::GemDirs).to receive(:dir)
          .with("metanorma").and_return(root)
      end

      def status
        log.add("generic.status", node, display: false, params: { stage: "x" })
      end

      def generic_catalog
        policy_file("generic", "messages.yml", <<~YAML)
          generic.status:
            translations:
              fr: "Statut inconnu {stage}"
            citation: "Guide §2"
            severity: 1
        YAML
      end

      it "loads publisher wording, citation and severity from Generic" do
        generic_catalog
        configure(":language: fr")
        expect(status).to have_attributes(message: "Statut inconnu x",
                                          citation: "Guide §2", severity: 1,
                                          policy: "error")
      end

      it "resolves an invocation alias above a namespaced flavor rule" do
        policy_file("generic", "metanorma.yml",
                    "rules:\n  generic.status:\n    severity: off\n")
        configure("", "GENERIC_2")
        expect(status).to have_attributes(policy: "error", severity: 2)
      end

      it "keeps the Generic suppression for an unrelated invocation" do
        policy_file("generic", "metanorma.yml",
                    "rules:\n  generic.status:\n    severity: off\n")
        configure("")
        expect(status).to be_nil
      end

      it "keeps a flavor filter when an invocation uses the other alias" do
        policy_file("generic", "metanorma.yml",
                    "rules:\n  GENERIC_2:\n    allow: ['^x ']\n")
        configure("", "generic.status")
        expect(status).to be_nil
      end

      it "resolves an invocation alias above a namespaced document rule" do
        configure(":validation-off: generic.status", "GENERIC_2")
        expect(status).to have_attributes(policy: "error", severity: 2)
      end
    end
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

  context "with a content-only rule and a legacy escalation" do
    before do
      log.suppression = Metanorma::Standoc::Validate::Suppression::Config
        .from_yaml_string(<<~YAML)
          rules:
            generic.status:
              allow: ['^draft ']
            GENERIC_2:
              severity: escalate
          category_rules:
            category:
              Document Attributes:
                severity: off
        YAML
    end

    def status(stage)
      log.add("generic.status", node, display: false, params: { stage: stage })
    end

    it "keeps the legacy escalation when the namespaced pattern misses" do
      status("invalid")
      expect(log.gate_failures.map(&:rule_id)).to eq(["generic.status"])
    end

    it "honors a matching namespaced pattern before the legacy severity" do
      status("draft")
      expect(log.suppressed_messages.first[:suppressed_by])
        .to include("^draft ")
    end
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

  # Run the former positional message definitions independently of the
  # migrated catalog. Translate only the two deliberately renamed ids.
  def previous_stream
    messages = {
      "STANDOC_47" => {
        category: "Crossreferences", severity: 0,
        error: "mismatch of callouts (%s) and annotations (%s)"
      },
      "GENERIC_2" => { category: "Document Attributes", severity: 2,
                       error: "%s is not a recognised status" },
    }
    previous = Metanorma::Utils::Log.new(messages.transform_keys(&:to_sym))
    previous.add("STANDOC_47", node, params: [2, 1], display: false)
    previous.add("GENERIC_2", nil, params: ["invalid"], display: false)
    codes = { "STANDOC_47" => "standoc.callouts.count",
              "GENERIC_2" => "generic.status" }
    previous.diagnostics.each { |d| d.rule_id = codes.fetch(d.rule_id) }
    report.from_log(previous, document: "doc")
  end

  def migrated_stream
    converter = Metanorma::Generic::Converter.new("generic", {})
    validator = Metanorma::Generic::Validate.new(converter)
    allow(validator).to receive(:recognised_stages).and_return(["draft"])
    validator.callouts_error(node, [1, 2], [1])
    validator.stage_validate(Nokogiri::XML(<<~XML))
      <bibdata><status><stage>invalid</stage></status></bibdata>
    XML
    report.from_log(converter.log, document: "doc")
  end

  it "preserves the pre-migration Standoc and Generic diagnostic stream" do
    diff = Metanorma::Parity::DiagnosticDiff.new(previous_stream,
                                                 migrated_stream).diff
    expect(diff).to be_empty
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

    def load_layers(document = "", **options)
      converter = Metanorma::Standoc::Converter.new("standoc", {})
      converter.log = log
      input = Asciidoctor.load("= Test\n:taste: sample\n#{document}\n", options)
      converter.init_diagnostic_catalog(input)
      converter.init_suppression(input)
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

    context "when the flavor also filters specific messages" do
      before do
        policy_file("standoc", "metanorma.yml", <<~YAML)
          rules:
            #{code}:
              severity: off
              allow: ['callouts [(]2[)]']
              exclude: ['callouts [(]3[)]']
        YAML
      end

      def emit_counts(number)
        params = counts.merge(callouts: number)
        log.add(code, node, display: false, params:)
      end

      it "audits a flavor allowance under a taste error policy" do
        load_layers
        emit_counts(2)
        expect(log.suppressed_messages.map { |e| e[:suppressed_by] })
          .to include(a_string_including("allowed by config"))
      end

      it "preserves a flavor exclusion under a taste severity override" do
        policy_file("sample", "messages.yml", "#{code}:\n  severity: 1\n")
        load_layers
        emit_counts(3)
        expect(log.suppressed_messages.map { |e| e[:suppressed_by] })
          .to include(a_string_including("excluded by config"))
      end

      it "gates messages that miss both flavor filters" do
        load_layers
        emit_counts(4)
        expect(log.gate_failures.map(&:rule_id)).to eq([code])
      end

      def load_category_escalation
        policy_file("sample", "messages.yml", "#{code}:\n  severity: 2\n")
        path = File.join(root, "invocation.yml")
        File.write(path, <<~YAML)
          category_rules:
            category:
              Crossreferences:
                severity: escalate
        YAML
        load_layers(validation_config: path)
      end

      it "escalates the category at invocation when both flavor filters miss" do
        load_category_escalation
        emit_counts(4)
        expect(log.gate_failures).to match([
          have_attributes(rule_id: code, severity: 2, policy: "error"),
        ])
      end

      it "keeps matching flavor filters ahead of invocation category rules" do
        load_category_escalation
        expect([emit_counts(2), emit_counts(3)]).to all(be_nil)
      end

      it "keeps flavor filters when a document overrides the severity" do
        load_layers(":validation-warning: #{code}")
        expect(emit_counts(2)).to be_nil
      end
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
