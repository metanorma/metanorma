require "spec_helper"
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

    # The schematron channel waits for #1381: this card ships the RNG
    # channel only, so the Schema mixin defines no schematron methods
    # and loads no schematron engine.
    it "offers no schematron channel yet" do
      mixin = Metanorma::Standoc::Validate::Schema
      schematron = %i(schematron_validate schematron_diagnostics
                      schematron_diagnostic claim_assert_id squash
                      schematron_assert_ids rule_assert_ids
                      rule_context_paths node_paths)
      defined = schematron.select do |m|
        mixin.method_defined?(m) || mixin.private_method_defined?(m)
      end

      expect(defined).to be_empty
      pending "moxml preloads Leptris Schematron during Standoc startup"
      expect($LOADED_FEATURES.grep(%r{leptris/xml/schematron})).to be_empty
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
