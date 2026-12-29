require "spec_helper"
require "json"
require "tmpdir"
require "fileutils"

# The build gate (metanorma/metanorma#1822): a diagnostic whose policy
# resolves to error fails the build, after the report is written.
module GateSpecHelpers
  # header ending at the last attribute line, so per-test attributes
  # interpolate into the document header
  HDR = <<~HDR.freeze
    = Document title
    Author
    :docfile: test.adoc
    :nodoc:
    :no-isobib:
  HDR

  BROKEN_XREF = <<~BODY.freeze

    [[X]]
    == Clause 1

    See <<UNDEFINED_REF>>.
  BODY

  # A broken xref is reported twice: STANDOC_38 (validation) and
  # STANDOC_75 (xref cleanup). Both are reclassified to warning.
  XREF_WARNING = ":validation-warning: STANDOC_38, STANDOC_75\n".freeze

  # Runs the block; returns the SystemExit status, nil when it completes.
  def exit_status
    yield
    nil
  rescue SystemExit => e
    e.status
  end

  # Files a gated run writes into the current directory. test.xml is not
  # one of them: it is a tracked file of the repo.
  RUN_OUTPUTS = %w(test.diagnostics.json test.xml.abort gate.xml.abort)
    .freeze

  def clean_run_outputs
    FileUtils.rm_f(RUN_OUTPUTS)
  end

  def xref_diagnostic(policy)
    a_hash_including("rule_id" => "STANDOC_38", "policy" => policy,
                     "message" => "Crossreference target UNDEFINED_REF " \
                                  "is undefined")
  end
end

# The card fixes this spec at spec/validate/gate_spec.rb; it covers Log,
# Validate and Compile, so no single described class matches the path.
RSpec.describe Metanorma::Compile do # rubocop:disable RSpec/SpecFilePathFormat
  include GateSpecHelpers

  describe Metanorma::Utils::Log do
    let(:log) do
      described_class.new(
        { FATAL: { category: "A", error: "fatal", severity: 0 },
          SERIOUS: { category: "A", error: "serious", severity: 1 },
          WARN: { category: "A", error: "warning", severity: 2 },
          INFO: { category: "A", error: "info", severity: 3 } },
      )
    end

    # reclassifies SERIOUS to a warning, as :validation-warning: does
    let(:reclassify_serious) do
      Class.new do
        def action_for(id:, **)
          id == "SERIOUS" or return nil
          { action: :reclassify, severity: 2, reason: "test" }
        end
      end.new
    end

    describe "#gate_failures" do
      it "lists the diagnostics whose policy is error" do
        %w(FATAL SERIOUS WARN INFO).each { |id| log.add(id, nil) }
        expect(log.gate_failures.map(&:rule_id)).to eq %w(FATAL SERIOUS)
      end

      it "leaves out a rule reclassified to warning" do
        log.suppression = reclassify_serious
        log.add("SERIOUS", nil)
        expect(log.gate_failures).to be_empty
      end

      it "leaves out a message that answers to a reclassified rule" do
        log.add_msg(RESTATED: { category: "A", error: "restated",
                                severity: 1, answers_to: %w(SERIOUS) })
        log.suppression = reclassify_serious
        log.add("RESTATED", nil, stage: :presentation)
        expect(log.gate_failures).to be_empty
      end

      def restatement_config
        Metanorma::Standoc::Validate::Suppression::Config
          .from_yaml_string(<<~YAML)
            rules:
              RESTATED:
                allow: ['other']
              WARN:
                severity: escalate
            category_rules:
              category:
                A: off
          YAML
      end

      it "checks the original rule before category fallback on a filter miss" do
        log.add_msg(RESTATED: { category: "A", error: "restated",
                                severity: 2, answers_to: %w(WARN) })
        log.suppression = restatement_config
        log.add("RESTATED", nil, stage: :presentation)
        expect(log.gate_failures.map(&:rule_id)).to eq %w(RESTATED)
      end

      it "includes an emitted diagnostic with error policy" do
        log.emit(Metanorma::Diagnostic.new(rule_id: "rng:x", severity: 1,
                                           policy: "error", message: "bad",
                                           stage: "validation"))
        expect(log.gate_failures.map(&:rule_id)).to eq ["rng:x"]
      end
    end
  end

  describe Metanorma::Standoc::Validate do
    let(:report_path) { "test.diagnostics.json" }
    let(:diagnostics) do
      JSON.parse(File.read(report_path, encoding: "utf-8"))["diagnostics"]
    end

    around do |example|
      clean_run_outputs
      example.run
      clean_run_outputs
    end

    def convert(header_extra = "")
      exit_status do
        Asciidoctor.convert(
          "#{GateSpecHelpers::HDR}#{header_extra}" \
          "#{GateSpecHelpers::BROKEN_XREF}",
          *OPTIONS,
        )
      end
    end

    context "with a broken xref (policy error)" do
      let!(:status) { convert }

      it "stops the build with a non-zero exit" do
        expect(status).to be_a(Integer).and be_positive
      end

      it "lists the xref in diagnostics.json" do
        expect(diagnostics).to include(xref_diagnostic("error"))
      end
    end

    context "with the xref rule reclassified to warning by suppression" do
      let!(:status) { convert(GateSpecHelpers::XREF_WARNING) }

      it "completes" do
        expect(status).to be_nil
      end

      it "reports the xref as a warning" do
        expect(diagnostics).to include(xref_diagnostic("warning"))
      end
    end

    it "does not gate novalid documents" do
      expect(convert(":novalid:\n")).to be_nil
    end
  end

  describe "#compile" do
    let(:dir) { Dir.mktmpdir("build-gate") }
    let(:diagnostics) do
      JSON.parse(File.read(File.join(dir, "gate.diagnostics.json")))
        .fetch("diagnostics")
    end

    after do
      FileUtils.rm_rf(dir)
      clean_run_outputs
    end

    def compile_doc(header_extra = "", extension_keys = [:xml])
      input = File.join(dir, "gate.adoc")
      File.write(input, "= X\nA\n:docnumber: 1\n:no-isobib:\n" \
                        "#{header_extra}#{GateSpecHelpers::BROKEN_XREF}")
      exit_status do
        described_class.new.compile(input, type: :generic,
                                           extension_keys: extension_keys,
                                           no_install_fonts: true)
      end
    end

    context "with a broken xref (policy error)" do
      let!(:status) { compile_doc }

      it "exits non-zero" do
        expect(status).to be_a(Integer).and be_positive
      end

      it "writes the report listing the xref" do
        expect(diagnostics).to include(xref_diagnostic("error"))
      end
    end

    # $! still holds an exception the caller has already rescued; it must
    # not be read as an error propagating out of #compile.
    context "when called inside the caller's rescue clause" do
      let(:compile) { described_class.new }

      before do
        allow(compile).to receive(:generate_outputs) do
          log = Metanorma::Utils::Log.new(
            { LATE: { category: "P", error: "late error", severity: 1 } },
          )
          log.add("LATE", nil, stage: :presentation)
          compile.instance_variable_set(:@log, log)
        end
      end

      # compiles a document with no diagnostics of its own from inside a
      # rescue clause; returns the SystemExit status, nil when it completes
      def compile_in_rescue_clause
        input = File.join(dir, "gate.adoc")
        File.write(input, "= X\nA\n:docnumber: 1\n:no-isobib:\n\n== Clause\n")
        exit_status do
          raise "handled by the caller"
        rescue StandardError
          compile.compile(input, type: :generic, extension_keys: [:xml],
                                 no_install_fonts: true)
        end
      end

      it "still gates an error-policy diagnostic raised after validation" do
        expect(compile_in_rescue_clause).to be_a(Integer).and be_positive
      end
    end

    context "with the xref rule reclassified to warning by suppression" do
      let!(:status) { compile_doc(GateSpecHelpers::XREF_WARNING) }

      it "exits 0" do
        expect(status).to be_nil
      end

      it "writes the report listing the xref as a warning" do
        expect(diagnostics).to include(xref_diagnostic("warning"))
      end
    end

    # The presentation stage restates the broken xref as ISODOC_1; it
    # follows the STANDOC_38 reclassification instead of gating again.
    context "with the xref rule reclassified and presentation XML output" do
      let!(:status) do
        compile_doc(GateSpecHelpers::XREF_WARNING, %i(xml presentation))
      end

      it "exits 0" do
        expect(status).to be_nil
      end

      it "reports the presentation-stage xref as a warning" do
        expect(diagnostics)
          .to include(a_hash_including("rule_id" => "ISODOC_1",
                                       "policy" => "warning"))
      end
    end
  end

  describe "#gate!" do
    let(:dir) { Dir.mktmpdir("build-gate") }
    let(:compile) { described_class.new }

    before do
      log = Metanorma::Utils::Log.new(
        { LATE: { category: "P", error: "late error", severity: 1 } },
      )
      log.add("LATE", nil, stage: :presentation)
      compile.instance_variable_set(:@log, log)
      compile.instance_variable_set(:@diagnostics_basename,
                                    File.join(dir, "gate"))
    end

    after { FileUtils.rm_rf(dir) }

    it "stops on an error-policy diagnostic raised after validation" do
      expect(exit_status { compile.gate!({}) })
        .to be_a(Integer).and be_positive
    end

    it "does not gate novalid builds" do
      expect(exit_status { compile.gate!(novalid: true) }).to be_nil
    end
  end
end
