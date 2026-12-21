require "spec_helper"

RSpec.describe Metanorma::Standoc do
  describe "schema validation" do
    it "validates a metadata-complete document against the compile schema" do
      input = <<~INPUT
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

      expect { Asciidoctor.convert(input, *OPTIONS) }
        .to output(/Syntax Valid!/).to_stderr
    end

    it "reports schema violations with line and column in the error log" do
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :docnumber: 1000
        :copyright-year: 2026
        :publisher: Ribose

        == Clause

        === Subclause

        Para
      INPUT
      allow_any_instance_of(Metanorma::Standoc::Validate::Schema)
        .to receive(:schema_validate_errors)
        .and_return([{ line: 1, column: 1, message: "injected violation" }])

      File.delete("test.err.html") if File.exist?("test.err.html")
      Asciidoctor.convert(input, *OPTIONS)
      expect(File.read("test.err.html")).to include("injected violation")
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

    let(:schematron) do
      <<~SCH
        <schema xmlns="http://purl.oclc.org/dsdl/schematron">
          <pattern id="paragraphs">
            <rule context="*[local-name() = 'p']">
              <assert id="para-has-id" test="@id">Paragraph needs an id</assert>
            </rule>
          </pattern>
        </schema>
      SCH
    end

    # The second <p> start tag ends at column 7 of line 4: the column is
    # the one after its ">", as for the RNG channel.
    let(:sch_xml) do
      <<~XML
        <doc xmlns="https://www.metanorma.org/ns/standoc">
          <sec>
            <p id="a">x</p>
            <p>y</p>
          </sec>
        </doc>
      XML
    end

    def write_tmp(content, ext)
      Tempfile.create(["schema_spec", ext]) do |f|
        f.write(content)
        f.close
        yield f.path
      end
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

    it "emits a schematron failure as a Diagnostic with line, column and " \
       "the assertion id" do
      validator = validator_class.new(sch_xml)
      write_tmp(schematron, ".sch") do |sch|
        write_tmp(sch_xml, ".xml") do |xml|
          validator.schematron_validate(sch, xml)
        end
      end
      expect(validator.log.diagnostics.size).to eq 1
      d = validator.log.diagnostics.first

      expect(d.rule_id).to eq "sch:para-has-id"
      expect(d.stage).to eq "validation"
      expect([d.source_span.line, d.source_span.column]).to eq [4, 8]
      expect(d.message).to eq "Paragraph needs an id"
      expect(d.message_ref).to eq "STANDOC_7"
    end

    # leptris's SVRL carries no @id; two asserts sharing a @test must
    # still each give their own id, by the rule context the failing
    # node matches.
    it "gives each schematron failure its own assertion id when two " \
       "asserts share a test" do
      schema = <<~SCH
        <schema xmlns="http://purl.oclc.org/dsdl/schematron">
          <pattern id="ids">
            <rule context="p"><assert id="p-id" test="@id">p needs id</assert></rule>
            <rule context="q"><assert id="q-id" test="@id">q needs id</assert></rule>
          </pattern>
        </schema>
      SCH
      xml = "<doc>\n  <p id=\"a\">x</p>\n  <p>y</p>\n  <q>z</q>\n</doc>\n"
      validator = validator_class.new(xml)
      write_tmp(schema, ".sch") do |s|
        write_tmp(xml, ".xml") { |x| validator.schematron_validate(s, x) }
      end
      found = validator.log.diagnostics.map do |d|
        [d.rule_id, d.source_span.line, d.source_span.column, d.message]
      end

      expect(found).to contain_exactly(["sch:p-id", 3, 6, "p needs id"],
                                       ["sch:q-id", 4, 6, "q needs id"])
    end

    def sch_findings(schema, xml)
      validator = validator_class.new(xml)
      write_tmp(schema, ".sch") do |s|
        write_tmp(xml, ".xml") { |x| validator.schematron_validate(s, x) }
      end
      validator.log.diagnostics.map do |d|
        [d.rule_id, d.source_span.line, d.source_span.column, d.message]
      end
    end

    def pq_xml
      "<doc>\n  <p id=\"a\">x</p>\n  <p>y</p>\n  <q>z</q>\n</doc>\n"
    end

    it "gives each of two patterns' asserts with the same context and " \
       "test its own id" do
      schema = <<~SCH
        <schema xmlns="http://purl.oclc.org/dsdl/schematron">
          <pattern id="A"><rule context="p"><assert id="a-id" test="@id">A says</assert></rule></pattern>
          <pattern id="B"><rule context="p"><assert id="b-id" test="@id">B says</assert></rule></pattern>
        </schema>
      SCH

      expect(sch_findings(schema, pq_xml))
        .to contain_exactly(["sch:a-id", 3, 6, "A says"],
                            ["sch:b-id", 3, 6, "B says"])
    end

    it "gives each of two asserts with the same test in one rule its " \
       "own id" do
      schema = <<~SCH
        <schema xmlns="http://purl.oclc.org/dsdl/schematron">
          <pattern id="A"><rule context="p">
            <assert id="first" test="@id">first</assert>
            <assert id="second" test="@id">second</assert>
          </rule></pattern>
        </schema>
      SCH

      expect(sch_findings(schema, pq_xml))
        .to contain_exactly(["sch:first", 3, 6, "first"],
                            ["sch:second", 3, 6, "second"])
    end

    it "gives both channels the same type, differing only in the " \
       "rule_id namespace" do
      rng = validator_class.new(rng_xml)
      rng.schema_validate(nil, schema)
      sch = validator_class.new(sch_xml)
      write_tmp(schematron, ".sch") do |s|
        write_tmp(sch_xml, ".xml") { |x| sch.schematron_validate(s, x) }
      end
      all = rng.log.diagnostics + sch.log.diagnostics

      expect(all.map(&:class).uniq).to eq [Metanorma::Diagnostic]
      expect(all.map { |d| d.rule_id.split(":").first }.uniq)
        .to contain_exactly("rng", "sch")
      expect(all.map(&:message_ref).uniq).to eq ["STANDOC_7"]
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

    it "keeps STANDOC_7 error-id filtering for the schema channels" do
      validator = validator_class.new(rng_xml)
      validator.log.suppress_log[:error_ids] << "STANDOC_7"
      validator.schema_validate(nil, schema)

      expect(validator.log.diagnostics).to be_empty
      expect(validator.log.messages).to be_empty
    end

    it "applies a STANDOC_7 suppression rule to the schema channels" do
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
end
