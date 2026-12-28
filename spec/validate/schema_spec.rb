require "spec_helper"
require "open3"
require "rbconfig"

RSpec.describe Metanorma::Standoc do
  describe "schema validation" do
    let(:valid_input) do
      <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :docnumber: 1000
        :copyright-year: 2026
        :publisher: Ribose

        == Clause
        Para
      INPUT
    end

    # The repository tracks test.err.html and test.xml in its root, so
    # these conversions run in a throwaway directory: written in the root,
    # their output would rewrite the tracked files. Returns the text of the
    # run's diagnostics report.
    def convert_in_tmpdir(input)
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          Asciidoctor.convert(input, *OPTIONS)
          diagnostics_text("test.diagnostics.json")
        end
      end
    end

    def injected_violation_log
      allow_any_instance_of(Metanorma::Standoc::Validate::Schema)
        .to receive(:schema_validate_errors)
        .and_return([{ line: 1, column: 1, message: "injected violation" }])
      convert_in_tmpdir(valid_input)
    end

    def tracked_outputs
      %w(test.err.html test.xml).to_h do |f|
        [f, File.exist?(f) ? File.binread(f) : nil]
      end
    end

    it "validates a metadata-complete document against the compile schema" do
      expect { convert_in_tmpdir(valid_input) }
        .to output(/Syntax Valid!/).to_stderr
    end

    it "leaves the repository's tracked test.err.html and test.xml alone" do
      before = tracked_outputs
      expect { convert_in_tmpdir(valid_input) }.to output.to_stderr
      injected_violation_log

      expect(tracked_outputs).to eq before
    end

    it "reports schema violations with line and column in the diagnostics " \
       "report" do
      expect(injected_violation_log).to include("injected violation")
    end

    it "aborts cleanly when the schema itself fails to parse" do
      conv = Metanorma::Standoc::Converter.new(:standoc, {})
      validator = Class.new do
        include Metanorma::Standoc::Validate::Schema
        def initialize(conv)
          @conv = conv
        end

        def to_xml(_doc)
          "<doc/>"
        end
      end.new(conv)
      allow(Leptris::XML::RelaxNG).to receive(:parse_file)
        .and_raise(Leptris::XML::Error, "schema parse failed: boom")
      allow(conv).to receive(:clean_abort)

      expect { validator.schema_validate({}, "stub.rng") }
        .not_to raise_error
      expect(conv).to have_received(:clean_abort)
        .with(/Schema validation failed with error/, {})
    end
  end

  describe "schema channel diagnostics" do
    let(:validator_class) do
      Class.new do
        include Metanorma::Standoc::Validate::Schema
        attr_reader :log

        def initialize(xml)
          @conv = Metanorma::Standoc::Converter.new(:standoc, {})
          @xml = xml
          @log = Metanorma::Utils::Log.new
          @log.add_msg(Metanorma::Standoc::Converter::STANDOC_LOG_MESSAGES)
        end

        def to_xml(_doc)
          @xml
        end
      end
    end

    let(:schema) do
      File.expand_path("../../lib/metanorma/validate/standoc-compile.rng",
                       __dir__)
    end

    # The <p> start tag ends at column 26 of line 5: the column is the
    # one after the tag's ">", as Jing reports it.
    let(:rng_xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
          <bibdata type="standard"><title>x</title></bibdata>
          <sections>
            <clause id="a">
              <p id="b" bogus="1">x</p>
            </clause>
          </sections>
        </metanorma>
      XML
    end

    it "emits an RNG violation as a Diagnostic with line, column and " \
       "rule_id" do
      validator = validator_class.new(rng_xml)
      validator.schema_validate(nil, schema)
      d = validator.log.diagnostics
        .find { |x| x.message == 'attribute "bogus" not allowed' }

      expect(d).to be_a(Metanorma::Diagnostic)
      expect(d.rule_id).to eq "rng:attr-not-allowed"
      expect(d.stage).to eq "validation"
      expect([d.source_span.line, d.source_span.column]).to eq [5, 27]
      expect(d.message_ref).to eq "STANDOC_7"
      expect([d.severity, d.policy]).to eq [2, "warning"]
    end

    it "keeps the Schematron channel separate from the RNG mixin" do
      mixin = Metanorma::Standoc::Validate::Schema
      schematron = %i(schematron_validate schematron_diagnostics
                      schematron_diagnostic claim_assert_id squash
                      schematron_assert_ids rule_assert_ids
                      rule_context_paths node_paths)
      defined = schematron.select do |m|
        mixin.method_defined?(m) || mixin.private_method_defined?(m)
      end

      expect(defined).to be_empty
    end

    # The full converter boots Moxml, which preloads every Leptris XML
    # autoload for Ractors. Isolate Schema with just its Utils namespace
    # so the load check measures the RNG compiler's own dependencies.
    it "loads and compiles the RNG schema without loading Schematron" do
      lib = File.expand_path("../../lib", __dir__)
      script = <<~RUBY
        module Metanorma
          module Standoc
            module Utils; end
          end
        end
        require "metanorma/validate/schema"
        validator = Object.new.extend(Metanorma::Standoc::Validate::Schema)
        validator.compiled_schema_rng(ARGV.fetch(0))
        puts $LOADED_FEATURES.grep(%r{leptris/xml/schematron})
      RUBY
      output, errors, status = Open3.capture3(RbConfig.ruby, "-I", lib,
                                              "-e", script, schema)
      expect(status).to be_success, errors
      expect(output).to be_empty
    end

    it "lists each emitted finding once in the err.html store, under " \
       "STANDOC_7 at its XML line and column" do
      validator = validator_class.new(rng_xml)
      validator.schema_validate(nil, schema)
      entry = validator.log.messages
        .find { |m| m[:error] == 'attribute "bogus" not allowed' }

      expect(validator.log.messages.size)
        .to eq validator.log.diagnostics.size
      expect(entry).to include(error_id: "STANDOC_7",
                               location: "XML Line 000005:27",
                               line: "000005", severity: 2)
    end

    it "keeps STANDOC_7 error-id filtering for the RNG channel" do
      validator = validator_class.new(rng_xml)
      validator.log.suppress_log[:error_ids] << "STANDOC_7"
      validator.schema_validate(nil, schema)

      expect(validator.log.diagnostics).to be_empty
      expect(validator.log.messages).to be_empty
    end

    it "applies a STANDOC_7 suppression rule to the RNG channel" do
      validator = validator_class.new(rng_xml)
      hook = Object.new
      def hook.action_for(id:, message:, **)
        (id == "STANDOC_7" && message.include?("bogus")) or return nil
        { action: :exclude, reason: "bogus attribute" }
      end
      validator.log.suppression = hook
      validator.schema_validate(nil, schema)

      expect(validator.log.diagnostics.map(&:message).join)
        .not_to include("bogus")
      expect(validator.log.suppressed_messages.map { |m| m[:error_id] })
        .to eq ["STANDOC_7"]
    end
  end

  describe "Schematron model rules" do
    let(:converter) { Metanorma::Standoc::Converter.new(:standoc, {}) }
    let(:model_validator) { Metanorma::Standoc::Validate.new(converter) }

    context "with rules for different flavors sharing the metanorma tag" do
      let(:converter) { Metanorma::Generic::Converter.new(:generic, {}) }
      let(:model_validator) { Metanorma::Generic::Validate.new(converter) }
      let(:root_rules) do
        Metanorma::Standoc::Validate::Schematron::RuleSet.from_yaml(<<~YAML)
          rules:
            - id: standoc-sections
              context: [Metanorma::Standoc::Document::Root]
              required: sections
              code: STANDOC_48
              message: Standoc needs sections
              severity: warning
            - id: generic-container
              context: [Metanorma::Generic::Document::Root]
              required: misccontainer
              code: STANDOC_48
              message: Generic needs a misc-container
              severity: warning
        YAML
      end

      before do
        converter.init_image(Asciidoctor.load(""))
        rules = model_validator.schematron_rules + root_rules.interpreted_rules
        allow(model_validator).to receive(:schematron_rules).and_return(rules)
      end

      def root_warnings(xml)
        model_validator.content_validate(Moxml.new.parse(xml))
        converter.log.diagnostics.map(&:message)
      end

      it "checks the Generic root and the shared title rules together" do
        xml = <<~XML
          <metanorma flavor="generic"><sections><clause><title>C</title>
            <table><tbody><tr><td>x</td></tr></tbody></table>
          </clause></sections></metanorma>
        XML
        expect(root_warnings(xml)).to contain_exactly(
          a_string_including("Generic needs a misc-container"),
          a_string_including("Table should have title"),
        )
      end

      it "accepts a mapped misc-container on the Generic root" do
        xml = '<metanorma flavor="generic"><misc-container/></metanorma>'
        expect(root_warnings(xml)).to be_empty
      end

      it "uses the converter backend when the flavor attribute is absent" do
        message = a_string_including("Generic needs a misc-container")
        expect(root_warnings("<metanorma/>")).to contain_exactly(message)
      end

      it "prefers the explicit document flavor over the converter backend" do
        expect(root_warnings('<metanorma flavor="standoc"/>'))
          .to contain_exactly(a_string_including("Standoc needs sections"))
      end

      it "falls back to the validator when neither name has a model" do
        allow(converter).to receive(:backend).and_return(:unregistered)
        expect(root_warnings('<metanorma flavor="unregistered"/>'))
          .to contain_exactly(a_string_including("Standoc needs sections"))
      end
    end

    it "runs the Schematron title rules on the semantic model" do
      xml = <<~XML
        <metanorma><sections><clause id="c"><title>Assets</title>
          <figure id="f" anchor="fig"><image src="a"/></figure>
          <table id="t"/>
        </clause></sections></metanorma>
      XML
      doc = Moxml.new.parse(xml)
      compiler = Leptris::XML::Schematron::Schema
      allow(compiler).to receive(:parse).and_call_original
      allow(compiler).to receive(:parse_file).and_call_original
      model_validator.asset_title_style(doc.root)
      expected = Metanorma::Utils::Log.new(converter.log_messages)
      clause = doc.root.elements.first.elements.first
      clause.elements.drop(1).each do |asset|
        message = "#{asset.name.capitalize} should have title"
        expected.add("STANDOC_48", asset, display: false, params: [message])
      end

      expect(compiler).not_to have_received(:parse)
      expect(compiler).not_to have_received(:parse_file)
      expect(converter.log.diagnostics.map(&:to_json))
        .to eq(expected.diagnostics.map(&:to_json))
      expect(converter.log.diagnostics.map(&:message_ref))
        .to eq(%w[STANDOC_48 STANDOC_48])
    end

    it "reads the fields used by all rules for the same figure" do
      extra = Metanorma::Standoc::Validate::Schematron::RuleSet.from_yaml(<<~YAML)
        rules:
          - id: image-anchor
            context: [Metanorma::Document::Components::AncillaryBlocks::FigureBlock]
            when_present: image
            required: anchor
            code: STANDOC_48
            message: Image needs an anchor
            severity: warning
      YAML
      rules = model_validator.schematron_rules + extra.interpreted_rules
      allow(model_validator).to receive(:schematron_rules).and_return(rules)
      doc = Moxml.new.parse(<<~XML)
        <metanorma><sections><clause>
          <figure id="a" anchor="fig"><image src="a"/></figure>
          <figure id="b"><name>Title</name><image src="b"/></figure>
          <figure id="c"><video src="c"/></figure>
        </clause></sections></metanorma>
      XML
      model_validator.asset_title_style(doc.root)
      expect(converter.log.diagnostics).to contain_exactly(
        have_attributes(node_id: "a", message: /Figure should have title/),
        have_attributes(node_id: "b", message: /Image needs an anchor/),
      )
    end

    it "warns about untitled tables in term definitions, notes and examples" do
      doc = Moxml.new.parse(<<~XML)
        <metanorma><sections><terms id="ts"><title>T</title>
          <term id="tm"><preferred>x</preferred>
            <definition>
              <verbal-definition><p>d</p></verbal-definition>
              <table id="t12"/>
            </definition>
            <termnote id="tn"><table id="t13"/></termnote>
            <termexample id="te"><table id="t14"/></termexample>
          </term>
        </terms></sections></metanorma>
      XML
      model_validator.asset_title_style(doc.root)

      findings = converter.log.diagnostics
      expect(findings.map(&:node_id)).to contain_exactly("t12", "t13", "t14")
      message = a_string_including("Table should have title")
      warning = have_attributes(rule_id: "STANDOC_48", policy: "warning",
                                message: message)
      expect(findings).to all(warning)
    end

    it "keeps the enclosing id and source context for each id-less asset" do
      doc = Moxml.new.parse(<<~XML)
        <metanorma><sections><clause id="c"><title>C</title>
          <figure><image src="a"/></figure>
          <table/>
          <table/>
        </clause></sections></metanorma>
      XML
      model_validator.asset_title_style(doc.root)

      expected = Metanorma::Utils::Log.new(converter.log_messages)
      clause = doc.root.elements.first.elements.first
      clause.elements.drop(1).each do |asset|
        message = "#{asset.name.capitalize} should have title"
        expected.add("STANDOC_48", asset, display: false, params: [message])
      end
      expect(converter.log.diagnostics.map(&:node_id)).to eq(%w[c c c])
      expect(converter.log.diagnostics.map(&:to_json))
        .to eq(expected.diagnostics.map(&:to_json))
    end

    it "gates untitled images in term examples and bibliography references" do
      config = Metanorma::Standoc::Validate::Suppression::Config
      converter.log.suppression = config.from_yaml_string(<<~YAML)
        rules:
          STANDOC_48:
            severity: escalate
      YAML
      doc = Moxml.new.parse(<<~XML)
        <metanorma>
          <sections><terms><term><termexample>
            <figure id="example"><image src="a"/></figure>
            <figure id="named"><name>Title</name><image src="b"/></figure>
          </termexample></term></terms></sections>
          <bibliography><references>
            <figure id="ref"><image src="c"/></figure>
            <figure id="other"><video src="d"/></figure>
          </references></bibliography>
        </metanorma>
      XML
      model_validator.asset_title_style(doc.root)

      failures = converter.log.gate_failures
      expect(failures.map(&:node_id)).to contain_exactly("example", "ref")
      expect(failures).to all(have_attributes(rule_id: "STANDOC_48",
                                              policy: "error"))
    end

    it "logs a flavor finding on a model without an id accessor" do
      rule_set = Metanorma::Standoc::Validate::Schematron::RuleSet
      config = rule_set.from_yaml(<<~YAML)
        rules:
          - id: main-clause
            context: [Metanorma::Standoc::Document::Sections::Sections]
            required: clause
            code: STANDOC_48
            message: Main section needs a clause
            severity: warning
      YAML
      allow(model_validator).to receive(:schematron_rules)
        .and_return(config.interpreted_rules)
      doc = Moxml.new.parse("<metanorma><sections/></metanorma>")
      model_validator.schematron_validate(doc.root)

      message = a_string_including("Main section needs a clause")
      expect(converter.log.diagnostics).to contain_exactly(
        have_attributes(rule_id: "STANDOC_48", node_id: nil,
                        message: message),
      )
    end

    it "interprets a flavor's YAML against a typed document" do
      rule_set = Metanorma::Standoc::Validate::Schematron::RuleSet
      config = rule_set.from_yaml(<<~YAML)
        rules:
          - id: clause-title
            context: [Metanorma::Standoc::Document::Sections::ClauseSection]
            except_under: [Metanorma::Standoc::Document::Sections::ClauseSection]
            required: title
            code: STANDOC_48
            message: Clause should have title
            severity: warning
      YAML
      allow(model_validator).to receive(:schematron_rules)
        .and_return(config.interpreted_rules)
      model = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
        <metanorma><sections>
          <clause id="outer"><title>Title</title><clause id="nested"/></clause>
          <clause id="missing"/>
        </sections></metanorma>
      XML

      expect(model_validator.schematron_diagnostics(model)).to contain_exactly(
        have_attributes(code: "STANDOC_48", location: "missing",
                        message: "Clause should have title",
                        severity: "warning"),
      )
    end

    it "checks nested image figures and accepts named and non-image assets" do
      model = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
        <metanorma><sections><clause id="c">
          <figure id="outer">
            <figure id="inner"><image src="a"/></figure>
          </figure>
          <figure id="named"><name>Title</name><image src="b"/></figure>
          <figure id="other"><video src="c"/></figure>
          <table id="table"><name>Title</name></table>
        </clause></sections></metanorma>
      XML

      expect(model_validator.schematron_diagnostics(model).map(&:location))
        .to eq(["inner"])
    end
  end
end
