require_relative "../spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Compile do
  let(:compiler) { described_class.new }
  let(:dir) { Dir.mktmpdir }
  let(:extensions) { "xml" }
  let(:options) { {} }

  # The SystemExit the compile ends with, or nil.
  let(:exit_error) do
    compiler.compile(source, type: "standoc", agree_to_terms: true, **options)
    nil
  rescue SystemExit => e
    e
  end

  after { FileUtils.rm_rf(dir) }

  def processor
    Metanorma::Registry.instance.find_processor(:standoc)
  end

  # A RuntimeError caused by an IOError caused by an ArgumentError.
  def chained_error
    begin
      begin
        raise ArgumentError, "bad attribute"
      rescue ArgumentError
        raise IOError, "include failed"
      end
    rescue IOError
      raise "parser blew up"
    end
  rescue RuntimeError => e
    e
  end

  def source
    File.join(dir, "doc.adoc").tap do |src|
      File.write(src, "= Title\n:docnumber: 1\n" \
                      ":mn-output-extensions: #{extensions}\n\nText.\n")
    end
  end

  def report
    exit_error
    Metanorma::Diagnostic::Report
      .from_json(File.read(File.join(dir, "doc.diagnostics.json")))
  end

  def stage_diagnostic(stage)
    report.diagnostics.find { |d| d.stage == stage }
  end

  def chain(diagnostic)
    [diagnostic, *diagnostic.causes.flat_map { |c| chain(c) }]
  end

  def chain_summary(diagnostic)
    chain(diagnostic).map { |d| [d.stage, d.rule_id, d.message] }
  end

  def expected_chain(stage)
    [[stage, "RuntimeError", "parser blew up"],
     [stage, "IOError", "include failed"],
     [stage, "ArgumentError", "bad attribute"]]
  end

  context "when the invocation escalates style warnings" do
    around { |example| Dir.chdir(dir) { example.run } }

    let(:options) do
      path = File.join(dir, "invocation.yml")
      File.write(path, "category_rules:\n  category:\n    Style: escalate\n")
      { validation_config: path }
    end

    def source
      super.tap do |src|
        File.write(src, "\n== Section\n\n|===\n|Cell\n|===\n", mode: "a")
      end
    end

    it "reports the error policy with the original warning severity" do
      expect(report.diagnostics).to include(
        have_attributes(rule_id: "standoc.style.table-title",
                        severity: 2, policy: "error"),
      )
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end
  end

  context "when the parser raises" do
    before do
      allow(processor).to receive(:input_to_isodoc).and_raise(chained_error)
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes an error-policy :parse Diagnostic with the backtrace" do
      expect(stage_diagnostic("parse")).to have_attributes(
        rule_id: "RuntimeError", policy: "error", severity: 0,
        message: "parser blew up", context: a_string_including(__FILE__)
      )
    end

    it "writes the cause chain to diagnostics.json" do
      expect(chain_summary(stage_diagnostic("parse")))
        .to eq expected_chain("parse")
    end

    it "prints no Ruby backtrace on stdout" do
      expect { exit_error }.not_to output(/\.rb:\d+:in /).to_stdout
    end

    context "with novalid" do
      let(:options) { { novalid: true } }

      it "re-raises the exception" do
        expect { exit_error }.to raise_error(RuntimeError, "parser blew up")
      end
    end
  end

  # The .xml input is only read by generate_semantic_xml; the parse that
  # raises on malformed XML is the one compile runs on the semantic XML.
  context "when the input XML is malformed" do
    def source
      File.join(dir, "doc.xml").tap do |src|
        File.write(src, "<metanorma><bibdata><title>x</title></bibdata>" \
                        "<sections><clause")
      end
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes an error-policy :parse Diagnostic" do
      expect(stage_diagnostic("parse")).to have_attributes(
        rule_id: "Moxml::ParseError", policy: "error", severity: 0,
      )
    end

    it "writes the parser's cause chain to diagnostics.json" do
      expect(chain(stage_diagnostic("parse")).map(&:rule_id))
        .to eq %w(Moxml::ParseError Leptris::XML::ParseError)
    end

    it "prints no Ruby backtrace on stdout" do
      expect { exit_error }.not_to output(/\.rb:\d+:in /).to_stdout
    end

    context "with novalid" do
      let(:options) { { novalid: true } }

      it "re-raises the exception" do
        expect { exit_error }.to raise_error(Moxml::ParseError)
      end
    end
  end

  # The converter's own rescue (Standoc::Base#document) sees the error
  # first; the caller's log must still end with one diagnostic for it.
  context "when the converter's makexml raises" do
    before do
      # rubocop:disable-next RSpec/AnyInstance
      allow_any_instance_of(Metanorma::Standoc::Converter)
        .to receive(:makexml).and_raise(chained_error)
    end

    it "writes one error Diagnostic, the :parse one" do
      errors = report.diagnostics.select { |d| d.policy == "error" }
      expect(errors.map { |d| [d.stage, d.rule_id] })
        .to eq [%w(parse RuntimeError)]
    end

    it "writes the cause chain to diagnostics.json" do
      expect(chain_summary(stage_diagnostic("parse")))
        .to eq expected_chain("parse")
    end
  end

  context "when the presentation converter raises with invalid UTF-8" do
    let(:extensions) { "xml,presentation" }

    before do
      error = RuntimeError.new((+"bad \xFF bytes").force_encoding("UTF-8"))
      allow(processor).to receive(:output).and_wrap_original do |m, *args|
        args[3] == :presentation and raise error
        m.call(*args)
      end
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes the :presentation Diagnostic with the message kept" do
      expect(stage_diagnostic("presentation"))
        .to have_attributes(rule_id: "RuntimeError",
                            message: "bad � bytes")
    end
  end

  context "when a section check raises" do
    # the validator's gate aborts through clean_abort, which writes
    # <basename>.xml.abort to the working directory
    around { |example| Dir.chdir(dir) { example.run } }

    before do
      error = chained_error
      allow(Metanorma::Standoc::Validate).to receive(:new)
        .and_wrap_original do |original, *args|
          original.call(*args).tap do |validator|
            allow(validator).to receive(:clause_title_style).and_raise(error)
          end
        end
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes a :composition Diagnostic with the cause chain" do
      expect(chain_summary(stage_diagnostic("composition")))
        .to eq expected_chain("composition")
    end
  end

  # A converter error inside @processor.output is pooled into
  # Compile#errors by isodoc_error_process; this is an exception that
  # escapes the output phase instead.
  context "when the presentation step raises" do
    let(:extensions) { "xml,presentation" }

    before do
      allow(compiler).to receive(:get_isodoc_options).and_raise(chained_error)
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes a :presentation Diagnostic with the cause chain" do
      expect(chain_summary(stage_diagnostic("presentation")))
        .to eq expected_chain("presentation")
    end
  end

  # The presentation converter itself raises, inside @processor.output,
  # where process_from_semantic_xml rescues it.
  context "when the presentation converter raises" do
    let(:extensions) { "xml,presentation" }

    before do
      error = chained_error
      allow(processor).to receive(:output).and_wrap_original do |m, *args|
        args[3] == :presentation and raise error
        m.call(*args)
      end
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes an error-policy :presentation Diagnostic with the backtrace" do
      expect(stage_diagnostic("presentation")).to have_attributes(
        rule_id: "RuntimeError", policy: "error", severity: 0,
        message: "parser blew up", context: a_string_including(__FILE__)
      )
    end

    it "writes the cause chain to diagnostics.json" do
      expect(chain_summary(stage_diagnostic("presentation")))
        .to eq expected_chain("presentation")
    end

    it "prints no Ruby backtrace on stdout" do
      expect { exit_error }.not_to output(/\.rb:\d+:in /).to_stdout
    end

    context "with novalid" do
      let(:options) { { novalid: true } }

      it "pools the error into Compile#errors as before" do
        exit_error
        expect(compiler.errors).to eq ["RuntimeError: parser blew up"]
      end
    end
  end

  # An output converter that runs from the presentation XML (html here)
  # raises inside @processor.output, where
  # process_output_from_presentation_xml rescues it.
  context "when the html converter raises" do
    let(:extensions) { "xml,html" }

    before do
      error = chained_error
      allow(processor).to receive(:output).and_wrap_original do |m, *args|
        args[3] == :html and raise error
        m.call(*args)
      end
    end

    it "exits non-zero" do
      expect(exit_error).to have_attributes(success?: false)
    end

    it "writes an error-policy :presentation Diagnostic" do
      expect(stage_diagnostic("presentation"))
        .to have_attributes(rule_id: "RuntimeError", policy: "error")
    end

    it "writes the cause chain to diagnostics.json" do
      expect(chain_summary(stage_diagnostic("presentation")))
        .to eq expected_chain("presentation")
    end

    it "prints no Ruby backtrace on stdout" do
      expect { exit_error }.not_to output(/\.rb:\d+:in /).to_stdout
    end

    it "still pools the failed artifact into Compile#errors" do
      exit_error
      expect(compiler.errors).to eq ["RuntimeError: parser blew up"]
    end

    context "with novalid" do
      let(:options) { { novalid: true } }

      it "prints the backtrace as before" do
        expect { exit_error }.to output(/\.rb:\d+:in /).to_stdout
      end

      it "pools the error into Compile#errors as before" do
        exit_error
        expect(compiler.errors).to eq ["RuntimeError: parser blew up"]
      end
    end
  end

  # Both output rescues, driven directly with a converter whose #output
  # raises: each must leave an error-policy Diagnostic the gate fails on.
  context "when an output converter raises outside a full compile" do
    let(:compiler) do
      described_class.new(log: log).tap do |c|
        c.instance_variable_set(:@processor, failing_converter)
        c.instance_variable_set(:@diagnostics_basename, File.join(dir, "doc"))
      end
    end

    def log
      @log ||= Metanorma::Utils::Log.new
    end

    def failing_converter
      Class.new { def output(*) = raise(ArgumentError, "boom in converter") }
        .new
    end

    def gated_rules
      log.gate_failures.map { |d| [d.stage, d.rule_id, d.policy] }
    end

    def from_presentation_xml
      compiler.process_output_from_presentation_xml(
        :html, { presentationxml: "in.xml", out: "out.html" }, {}, {}
      )
    end

    def from_semantic_xml
      compiler.process_from_semantic_xml(
        :doc, { xml: "in.xml", out: "out.doc" }, "<x/>", {}, {}
      )
    end

    it "gates on a converter run from the presentation XML" do
      from_presentation_xml
      expect(gated_rules).to eq [%w(presentation ArgumentError error)]
    end

    it "prints no backtrace for a converter run from the presentation XML" do
      expect { from_presentation_xml }.not_to output(/\.rb:\d+:in /).to_stdout
    end

    it "gates on a non-presentation converter run from the semantic XML" do
      from_semantic_xml
      expect(gated_rules).to eq [%w(presentation ArgumentError error)]
    end

    it "prints no backtrace for a converter run from the semantic XML" do
      expect { from_semantic_xml }.not_to output(/\.rb:\d+:in /).to_stdout
    end
  end
end
