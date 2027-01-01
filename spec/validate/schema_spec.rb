require "spec_helper"
require "open3"
require "rbconfig"
require_relative "../../script/benchmark_schema"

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
        .to receive(:schema_validate_xml_errors)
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

    def compile_schema_errors(xml)
      validator = Class.new { include Metanorma::Standoc::Validate::Schema }.new
      schema = File.expand_path("../../lib/metanorma/validate/" \
                                "standoc-compile.rng", __dir__)
      validator.schema_validate_xml_errors(schema, xml)
    end

    it "accepts security and recipient in the bibdata extension" do
      xml = nil
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) { xml = Asciidoctor.convert(valid_input, *OPTIONS) }
      end
      metadata = "<security>unrestricted</security>" \
                 "<recipient>comments@example.org</recipient></ext>"

      expect(compile_schema_errors(xml.sub("</ext>", metadata))).to eq []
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

    let(:valid_rng_xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic"
          version="3.6.18" schema-version="v2.3.0" flavor="standoc">
          <bibdata type="standard"><title>x</title><docidentifier>X</docidentifier></bibdata>
          <sections>
            <clause id="a">
              <p id="b">x</p>
            </clause>
          </sections>
        </metanorma>
      XML
    end

    # Jing 20091111 -i, using the grammar immediately before the switch
    # to leptris (27afe5e1d^). Replay the recorded findings without a JVM.
    def validation_positions(xml)
      validator = validator_class.new(xml)
      validator.schema_validate(nil, schema)
      validator.log.diagnostics.map do |finding|
        [finding.source_span.line, finding.source_span.column]
      end
    end

    it "matches Jing on the mn-samples-iala R1025 semantic document" do
      dir = File.expand_path("../fixtures/parity/r1025", __dir__)
      xml = Asciidoctor.convert(
        File.read(File.join(dir, "document.adoc")),
        backend: :standoc, header_footer: true, safe: :safe, base_dir: dir,
        attributes: %w[novalid nodoc no-isobib]
      )
      expect(validation_positions(xml)).to eq([[5, 272]])
    end

    it "reports shifted positions separately from changes in validity" do
      jing = [[29, 10, 'element "clause" incomplete; expected element "p"']]
      leptris = [[27, 10, 'element "clause" incomplete; expected element "ul"']]
      expect(SchemaBenchmark.compare(jing, leptris))
        .to include(jing_valid: false, leptris_valid: false, comparable: 1,
                    moved: [[[29, 10], [27, 10]]])
      expect(SchemaBenchmark.compare(jing, []))
        .to include(jing_valid: false, leptris_valid: true, comparable: 0)
    end

    it "refuses to compare a sample whose bytes changed after Jing ran" do
      record = { "path" => "input.xml",
                 "sha256" => Digest::SHA256.hexdigest(rng_xml) }
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "input.xml"), "#{rng_xml}\n")
        expect { SchemaBenchmark.input_path(dir, record) }
          .to raise_error(/XML differs from the Jing input/)
      end
    end

    it "keeps moved pairs visible when recovery flags different parents" do
      xml = "<doc>\n<td><note/></td>\n<clause><note/></clause>\n</doc>"
      message = 'element "note" not allowed here'
      errors = [[2, 12, message]]
      report = [{ line: 3, column: 16, message: message }]
      validator = double(schema_validate_errors: report)
      Tempfile.create(["recovery", ".xml"]) do |file|
        File.binwrite(file.path, xml)
        row = { "path" => File.basename(file.path), "errors" => errors,
                "sha256" => Digest::SHA256.hexdigest(xml), "seconds" => 0.1 }
        dir = File.dirname(file.path)
        result = SchemaBenchmark.replay(validator, schema, dir, row)
        sites = { jing: "/doc/td/note", leptris: "/doc/clause/note" }
        expect(result).to include(comparable: 1, moved: [[[2, 12], [3, 16]]],
                                  different_parents: [sites])
      end
    end

    it "matches Jing on a valid document and the positions of isolated " \
       "attribute and child errors", :aggregate_failures do
      xml = valid_rng_xml
      expect(validation_positions(xml)).to be_empty
      expect(validation_positions(xml.sub('id="b"', 'id="b" bogus="1"')))
        .to eq([[6, 27]])
      expect(validation_positions(xml.sub("x</p>", "<fred/></p>")))
        .to eq([[6, 24]])
    end

    it "accepts the mixed block and subclause structure from MBx-IF",
       :aggregate_failures do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic"
          version="3.6.19" schema-version="v2.3.0" flavor="standoc">
          <bibdata type="standard"><title>x</title><docidentifier>X</docidentifier></bibdata>
          <sections><clause id="main">
            <p id="a">a</p>
            <ul id="u"><li><p id="b">b</p></li></ul>
            <clause id="child"><p id="c"><bookmark id="i" anchor="k"/>t</p></clause>
          </clause></sections>
        </metanorma>
      XML
      rng = Leptris::XML::RelaxNG.parse_file(schema)
      expect(rng.valid?(Leptris::XML.parse(xml, readonly: true))).to be(true)
      expect(validation_positions(xml)).to be_empty
      invalid = xml.sub('id="u"', 'id="u" bogus="1"')
      doc = Leptris::XML.parse(invalid, readonly: true)
      expect(rng.valid?(doc)).to be(false)
      expect(validation_positions(invalid)).to include([6, 26])
    end

    it "accepts SVG-namespaced embedded SVG with attributes", :aggregate_failures do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic"
          version="3.6.18" schema-version="v2.3.0" flavor="standoc">
          <bibdata type="standard">
            <title language="en" type="main">T</title>
            <docidentifier primary="true" type="ISO">1</docidentifier>
            <docnumber>1</docnumber>
            <contributor><role type="author"/><organization>
              <name>A</name>
              <logo><image src="x.svg" mimetype="image/svg+xml"><svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" viewBox="0 0 10 10"><rect x="0" y="0" width="10" height="10" style="fill:red"/></svg></image></logo>
            </organization></contributor>
            <language>en</language><script>Latn</script>
          </bibdata>
          <sections><clause id="c" obligation="normative"><title id="t">S</title><p id="p">Text.</p></clause></sections>
        </metanorma>
      XML
      validator = validator_class.new(xml)
      expect(validator.schema_validate_xml_errors(schema, xml)).to be_empty
    end

    it "allows attributes on open-ended metanorma-extension data",
       :aggregate_failures do
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic"
          version="3.6.18" schema-version="v2.3.0" flavor="standoc">
          <bibdata type="standard">
            <title language="en" type="main">T</title>
            <docidentifier primary="true" type="ISO">1</docidentifier>
            <docnumber>1</docnumber>
            <language>en</language><script>Latn</script>
          </bibdata>
          <metanorma-extension><semantic-metadata><stage-published>true</stage-published></semantic-metadata><presentation-metadata><coverpage-image><image src="a.png" alt="cover"/></coverpage-image></presentation-metadata><attachment name="a.yml">data</attachment></metanorma-extension>
          <sections><clause id="c" obligation="normative"><title id="t">S</title><p id="p">Text.</p></clause></sections>
        </metanorma>
      XML
      validator = validator_class.new(xml)
      expect(validator.schema_validate_xml_errors(schema, xml)).to be_empty
    end

    it "accepts text-width as an image and figure size", :aggregate_failures do
      xml = valid_rng_xml.sub("</clause>", <<~XML)
        <figure id="fig" width="text-width">
          <name id="fn">Figure</name>
          <image id="img" src="a.png" mimetype="image/png" width="text-width" height="auto" filename="a.png"/>
        </figure></clause>
      XML
      validator = validator_class.new(xml)
      expect(validator.schema_validate_xml_errors(schema, xml)).to be_empty
    end

    it "requires a bookmark id and forbids bookmark content",
       :aggregate_failures do
      rng = Leptris::XML::RelaxNG.parse_file(schema)
      invalid = valid_rng_xml.sub("x</p>", '<bookmark id="i" bogus="1"/>x</p>')
      expect(validation_positions(invalid)).to eq([[6, 45]])
      ["<bookmark/>", '<bookmark id="i">text</bookmark>'].each do |bookmark|
        xml = valid_rng_xml.sub("x</p>", "#{bookmark}x</p>")
        expect(rng.valid?(Leptris::XML.parse(xml, readonly: true))).to be(false)
      end
    end

    {
      "<xref/>" => ["target", 24],
      "<bookmark/>" => ["id", 28],
      '<bookmark anchor="k"/>' => ["id", 39],
      "<link>x</link>" => ["target", 23],
      '<stem type="AsciiMath">x</stem>' => ["block", 40],
      '<stem block="false">x</stem>' => ["type", 37],
      '<eref bibitemid="ref"/>' => ["citeas", 40],
    }.each do |element, (attribute, column)|
      it "reports the missing #{attribute} on #{element} through STANDOC_7",
         :aggregate_failures do
        xml = valid_rng_xml.sub("x</p>", "#{element}x</p>")
        validator = validator_class.new(xml)
        expect { validator.schema_validate(nil, schema) }
          .not_to output(/Syntax Valid!/).to_stderr
        span = have_attributes(line: 6, column: column)
        expect(validator.log.diagnostics).to match([
          have_attributes(message_ref: "STANDOC_7",
                          rule_id: "rng:missing-required-attr",
                          message: /missing required attribute "#{attribute}"/,
                          source_span: span),
        ])
      end
    end

    it "reports each missing attribute alongside other schema errors" do
      xml = valid_rng_xml.sub("x</p>", "<xref/><bookmark/>x</p>")
        .sub('id="b"', 'id="b" bogus="1"')
      expect(validation_positions(xml))
        .to contain_exactly([6, 27], [6, 34], [6, 45])
    end

    it "reports the required admonition type and table cell id",
       :aggregate_failures do
      block = '<admonition id="t"><p id="b">x</p></admonition>'
      table = '<table id="u"><tbody><tr><td>x</td></tr></tbody></table>'
      expect(validation_positions(valid_rng_xml.sub('<p id="b">x</p>', block)))
        .to eq([[6, 26]])
      expect(validation_positions(valid_rng_xml.sub('<p id="b">x</p>', table)))
        .to eq([[6, 36]])
    end

    it "allows optional attributes from both grammars in any order" do
      xml = valid_rng_xml.sub("x</p>", <<~XML.chomp)
        <bookmark anchor="k" id="i" source="a"/>
        <xref style="short" target="a" type="inline" to="b"/>
        <link style="short" target="https://example.org">x</link>
        <stem block="false" type="AsciiMath">x</stem></p>
      XML
      expect(validation_positions(xml)).to be_empty
    end

    it "reports text inside a bookmark through STANDOC_7",
       :aggregate_failures do
      xml = valid_rng_xml.sub("x</p>", '<bookmark id="i">text</bookmark>x</p>')
      validator = validator_class.new(xml)
      expect { validator.schema_validate(nil, schema) }
        .not_to output(/Syntax Valid!/).to_stderr
      expect(validator.log.diagnostics).to match([
        have_attributes(message_ref: "STANDOC_7", stage: "validation",
                        message: /text not allowed/,
                        source_span: have_attributes(line: 6, column: 40)),
      ])
    end

    it "locates bookmark text at the closing tag after multibyte text" do
      xml = valid_rng_xml.sub("x</p>", "<bookmark id='i'>\n日本</bookmark></p>")
      expect(validation_positions(xml)).to eq([[7, 5]])
    end

    it "reports an incomplete clause at its closing tag like Jing" do
      xml = valid_rng_xml.sub('id="a"', 'id="a" type="scope"')
        .sub(/<p .*?<\/p>/, '<title id="t">Empty</title>')
      expect(validation_positions(xml)).to eq([[7, 14]])
    end

    it "excludes trailing whitespace from an incomplete root's location" do
      xml = valid_rng_xml.sub(%r{<sections>.*?</sections>}m, "")
      expect(validation_positions("#{xml}\n")).to eq([[5, 13]])
    end

    it "counts XML columns in characters after non-ASCII text" do
      xml = valid_rng_xml.sub("x</p>", "日本語<bad/></p>")
      expect(validation_positions(xml)).to eq([[6, 26]])
    end

    it "counts a supplementary character as two UTF-16 units" do
      xml = valid_rng_xml.sub("x</p>", "😀<bad/></p>")
      expect(validation_positions(xml)).to eq([[6, 25]])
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
    # autoload for Ractors. Load the RNG compiler with its cache context
    # and Utils namespace in isolation.
    it "loads and compiles the RNG schema without loading Schematron" do
      lib = File.expand_path("../../lib", __dir__)
      script = <<~RUBY
        module Metanorma
          module Standoc
            module Utils; end
          end
        end
        require "metanorma/context"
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

    it "uses the walker without preempting the SiteModel autoload" do
      site = Metanorma::Document::SiteModel
      expect(site::ModelWalker).to respond_to(:each_node)
      expect(site).to be < Lutaml::Model::Serializable
    end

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
        expect(model_validator.validation_flavor).to eq "generic"
        message = a_string_including("Generic needs a misc-container")
        expect(root_warnings('<metanorma flavor="unregistered"/>'))
          .to contain_exactly(message)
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
        expected.add("standoc.style.#{asset.name}-title", asset,
                     display: false, params: [message])
      end

      expect(compiler).not_to have_received(:parse)
      expect(compiler).not_to have_received(:parse_file)
      expect(converter.log.diagnostics.map(&:to_json))
        .to eq(expected.diagnostics.map(&:to_json))
      expect(converter.log.diagnostics.map(&:message_ref))
        .to eq(%w[standoc.style.figure-title standoc.style.table-title])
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
      warning = have_attributes(rule_id: "standoc.style.table-title",
                                policy: "warning", message: message)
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
        expected.add("standoc.style.#{asset.name}-title", asset,
                     display: false, params: [message])
      end
      entries = converter.log.messages
      expect(entries.map { |e| e[:id] }).to eq(%w[c c c])
      expect(entries.map { |e| e[:context] })
        .to eq(clause.elements.drop(1).map(&:to_xml))
      # Namespaced diagnostics aggregate per rule and anchor (#2079).
      expect(converter.log.diagnostics.map(&:node_id)).to eq(%w[c c])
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
      expect(failures).to all(
        have_attributes(rule_id: "standoc.style.figure-title", policy: "error"),
      )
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

    def status_rules(allowed, message: "'%s' is not a status")
      Metanorma::Standoc::Validate::Schematron::RuleSet.from_yaml(<<~YAML)
        rules:
          - id: status
            context: [Metanorma::Document::Relaton::DocumentStatus]
            except_under: [Metanorma::Document::Relaton::DocumentRelation]
            required: stage
            allowed_values: #{allowed}
            code: STANDOC_48
            message: "#{message}"
            severity: warning
      YAML
        .interpreted_rules
    end

    def status_document(status)
      related = "<bibitem><status><stage>old</stage></status></bibitem>"
      Moxml.new.parse(<<~XML).root
        <metanorma><bibdata><status>#{status}</status>
          <relation type="x">#{related}</relation>
        </bibdata></metanorma>
      XML
    end

    def status_findings(status, allowed: "[' draft ', published]")
      allow(model_validator).to receive(:schematron_rules)
        .and_return(status_rules(allowed))
      model_validator.schematron_validate(status_document(status))
      converter.log.diagnostics.map(&:message)
    end

    it "reports only the unlisted value, ignoring surrounding whitespace" do
      stages = "<stage> published\n</stage><stage>draft</stage>" \
               "<stage>final</stage>"
      expect(status_findings(stages))
        .to contain_exactly(a_string_including("'final' is not a status"))
    end

    ["<stage/>", ""].each do |status|
      it "reports an empty value for the status #{status.inspect}" do
        expect(status_findings(status))
          .to contain_exactly(a_string_including("'' is not a status"))
      end
    end

    it "reports a missing value even when the list holds an empty one" do
      expect(status_findings("", allowed: "['']"))
        .to contain_exactly(a_string_including("'' is not a status"))
    end

    it "names every unlisted value in one finding" do
      stages = "<stage>a</stage><stage>b</stage><stage>a</stage>"
      expect(status_findings(stages))
        .to contain_exactly(a_string_including("'a, b' is not a status"))
    end

    def license_rules(allowed)
      Metanorma::Standoc::Validate::Schematron::RuleSet.from_yaml(<<~YAML)
        rules:
          - id: license
            context: [Metanorma::Document::Components::BibData::BibliographicItem]
            required: license
            allowed_values: #{allowed}
            code: STANDOC_48
            message: "'%s' is not a license"
            severity: warning
          - id: number
            context: [Metanorma::Document::Components::BibData::BibliographicItem]
            required: docnumber
            code: STANDOC_48
            message: Needs a number
            severity: warning
      YAML
        .interpreted_rules
    end

    def numbered_item(content)
      Moxml.new.parse(<<~XML).root
        <metanorma xmlns:o="urn:other"><bibdata>
          #{content}<docnumber>1</docnumber>
        </bibdata></metanorma>
      XML
    end

    def license_findings(licenses, allowed: "[allowed]")
      allow(model_validator).to receive(:schematron_rules)
        .and_return(license_rules(allowed))
      model_validator.schematron_validate(numbered_item(licenses))
      converter.log.diagnostics.map(&:message)
    end

    it "reads a string field as the parser does, comments apart" do
      expect(license_findings("<license>al<?p?>l<!-- c -->owed</license>"))
        .to be_empty
    end

    it "reports all the text of a string field with markup" do
      expect(license_findings("<license>all<em>x</em>owed</license>"))
        .to contain_exactly(a_string_including("'allxowed' is not a license"))
    end

    it "leaves out an element of a namespace declared on the root" do
      licenses = "<o:license>x</o:license><license>allowed</license>"
      expect(license_findings(licenses)).to be_empty
    end

    it "reads the value of a document in the Metanorma namespace" do
      allow(model_validator).to receive(:schematron_rules)
        .and_return(license_rules("[allowed]"))
      root = Moxml.new.parse(<<~XML).root
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" xmlns:o="urn:a&amp;b"><bibdata>
          <license>x</license><o:license>y</o:license><docnumber>1</docnumber>
        </bibdata></metanorma>
      XML
      model_validator.schematron_validate(root)
      expect(converter.log.diagnostics.map(&:message))
        .to contain_exactly(a_string_including("'x' is not a license"))
    end

    it "treats an empty string field as absent, whatever the list holds" do
      expect(license_findings("<license/>", allowed: "['']"))
        .to contain_exactly(a_string_including("'' is not a license"))
    end

    it "rejects a rule that cannot compare or report a value" do
      ["[]", "[draft, ~]", "[{a: b}]", "[no]", "[007]"].each do |allowed|
        expect { status_rules(allowed) }.to raise_error(ArgumentError)
      end
      expect { status_rules("[[draft]]") }
        .to raise_error(Lutaml::Model::InvalidFormatError)
      expect { status_rules("[draft]", message: "Bad status") }
        .to raise_error(ArgumentError)
    end

    it "rejects a list on a field that is not one text, or with no field" do
      item = "Metanorma::Document::Components::BibData::BibliographicItem"
      text = "Metanorma::Document::Components::DataTypes::FormattedString"
      [[item, "required: hidden, "], [item, "required: status, "], [item, ""],
       [text, "required: value, "]].each do |context, field|
        rules = Metanorma::Standoc::Validate::Schematron::RuleSet.from_yaml(
          "rules: [{id: s, #{field}context: [#{context}], " \
          "allowed_values: ['1'], message: '%s'}]",
        )
        expect { rules.interpreted_rules }.to raise_error(ArgumentError)
      end
    end
  end

  describe "passthrough fragment validation" do
    def valid_fragment?(xml)
      conv = Metanorma::Standoc::Converter.new(:standoc, {})
      conv.validate_class.new(conv).validate_document_fragment(xml).first
    end

    it "rejects text inside a bookmark but accepts text after it",
       :aggregate_failures do
      expect(valid_fragment?('<p><bookmark id="x">text</bookmark></p>'))
        .to be false
      cdata = '<p><bookmark id="x"><![CDATA[text]]></bookmark></p>'
      expect(valid_fragment?(cdata)).to be false
      expect(valid_fragment?('<p><bookmark id="x"/>text</p>')).to be true
      expect(valid_fragment?('<p><bookmark id="x"> </bookmark></p>')).to be true
    end

    it "rejects what leptris does not expect", :aggregate_failures do
      expect(valid_fragment?("<formula><fred/></formula>")).to be false
      expect(valid_fragment?("<formulae><stem/></formulae>")).to be false
      expect(valid_fragment?("<p><fred/></p>")).to be false
      expect(valid_fragment?("<paragraph>x</paragraph>")).to be false
    end

    it "accepts elements defined under another name", :aggregate_failures do
      expect(valid_fragment?("<p>text</p>")).to be true
      expect(valid_fragment?('<link target="http://a.com">a</link>'))
        .to be true
      expect(valid_fragment?('<p><fn reference="1"><p>x</p></fn></p>'))
        .to be true
      expect(valid_fragment?("<title>x</title>")).to be true
    end

    it "rejects elements with no definition of their own",
       :aggregate_failures do
      expect(valid_fragment?("<year><fred/></year>")).to be false
      expect(valid_fragment?("<mi>x</mi>")).to be false
      expect(valid_fragment?("<math><mi>x</mi></math>")).to be false
    end

    it "accepts an expected fragment, even with a bad attribute" do
      expect(valid_fragment?('<formula bogus="1"><stem/></formula>'))
        .to be true
    end
  end
end
