require "spec_helper"
require "fileutils"
require "tmpdir"
require_relative "support/helpers"

RSpec.describe Metanorma::Generic do
  context "customize directive" do
    subject(:config) { Metanorma::Generic.configuration }
    let(:config_file) { Tempfile.new("my_custom_config_file.yml") }
    let(:outdir) { File.dirname(config_file) }
    let(:organization_name_short) { "Test" }
    let(:organization_name_long) { "Test Corp." }
    let(:document_namespace) { "https://example.com/" }
    let(:fonts_manifest) do
      { "TeXGyreChorus" => ["Regular"] }
    end
    let(:input) do
      <<~"INPUT"
        = Document title
        Author
        :customize: #{config_file.path}
        :docfile: test.adoc
        :novalid:
      INPUT
    end
    let(:yaml_content) do
      {
        "organization_name_short" => organization_name_short,
        "organization_name_long" => organization_name_long,
        "document_namespace" => document_namespace,
        "doctypes" => ["standard", "guide"],
        "published_stages" => ["approved"],
        "default_doctype" => "standard",
        "fonts_manifest" => fonts_manifest,
      }
    end

    before do
      FileUtils.rm_f "test.html"
      FileUtils.mkdir_p "#{outdir}/ass1ets"
      FileUtils.cp "spec/metanorma/generic/assets/i18n.yaml", "#{outdir}/ass1ets"
      yaml_content["i18nyaml"] = "#{outdir}/ass1ets/i18n.yaml"
      config_file.tap { |file| file.puts(yaml_content.to_yaml) }.close

      Metanorma::Generic.configure do |config|
        config.organization_name_short = ""
        config.organization_name_long = ""
        config.document_namespace = ""
        config.i18nyaml = ""
      end
    end

    after do
      FileUtils.rm_f "test.html"
    end

    it "recognizes `customize` option and uses supplied file as the config file" do
      expect { Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS) }
        .to(change do
              [config.organization_name_short, config.organization_name_long,
               config.document_namespace, config.i18nyaml]
            end.from(["", "", "", ""])
              .to([organization_name_short, organization_name_long,
                   document_namespace, "#{outdir}/ass1ets/i18n.yaml"]))
    end

    it "uses config to populate fonts" do
      Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS)
      registry = Metanorma::Registry.instance
      registry.register(Metanorma::Generic::Processor)
      expect(registry.find_processor(:generic).fonts_manifest)
        .to eq(fonts_manifest)
    end
  end

  context "with configuration options" do
    subject(:convert) do
      Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS)
    end

    context "organization" do
      let(:input) { File.read(fixture_path("metanorma/test_input.adoc")) }
      let(:output) do
        File.read(fixture_path("metanorma/test_output.xml")) %
          { organization_name_short: organization_name_short,
            organization_name_long: organization_name_long,
            metadata_extensions_out: "<security>Client Confidential</security>" \
                                     "<insecurity>Client Unconfidential</insecurity>",
            document_namespace: document_namespace,
            docidentifier: "Test Corp. 1000 Working Draft",
            stage_published: false,
            stage: "working-draft",
            workgroup1: "",
            workgroup2: "",
            version: Metanorma::Generic::VERSION }
      end

      let(:organization_name_short) { "Test" }
      let(:organization_name_long) { "Test Corp." }
      let(:document_namespace) { "https://example.com/" }
      let(:docid_template) do
        "{{ organization_name_long }} {{ docnumeric }} {{ stage }}"
      end
      let(:docid_template_bibdata) do
        "{{ bibdata.status.stage.content }} {{ bibdata.ext.doctype.content }} {{ bibdata.docnumber }}"
      end
      let(:metadata_extensions) { ["security", "insecurity"] }
      let(:metadata_extensions1) do
        {
          "comment-period" => {
            "comment-period-type" => { "_output" => "type",
                                       "_attribute" => true },
            "comment-period-from" => { "_output" => "from", "_list" => true },
            "comment-period-to" => { "_output" => "to" },
            "reply-to" => nil, "more" => { "more1" => nil }
          }, "security" => nil
        }
      end
      let(:metadata_extensions2) do
        {
          "comment-period" => {
            "comment-period-typex" => { "_output" => "type",
                                        "_attribute" => true },
            "comment-period-fromx" => { "_output" => "from", "_list" => true },
            "comment-period-tox" => { "_output" => "to" },
            "reply-to" => nil, "more" => { "more1" => nil }
          }, "security" => nil
        }
      end
      let(:stage_abbreviations) { { "ready" => "", "steady" => "" } }
      let(:doctypes) { { "lion" => nil, "elephant" => "E" } }
      let(:default_doctype) { "elephant" }
      let(:default_stage) { "working-draft" }
      let(:termsdefs_titles) { ["ABC", "DEF"] }
      let(:symbols_titles) { ["GHI", "JKL"] }
      let(:normref_titles) { ["MNO", "PQR"] }
      let(:bibliography_titles) { ["STU", "VWX"] }
      let(:committees) { ["YZ1", "234"] }
      let(:relations) { ["supersedes", "superseded-by"] }
      let(:i18nyaml) { "spec/metanorma/generic/assets/i18n.yaml" }
      let(:i18nyaml1) { { "en" => "spec/metanorma/generic/assets/i18n.yaml" } }
      let(:published_stages) { ["approved"] }
      let(:boilerplate) { "spec/metanorma/generic/fixtures/metanorma/boilerplate.xml" }
      let(:boilerplate1) do
        { "en" => "spec/metanorma/generic/fixtures/metanorma/boilerplate.xml" }
      end

      before do
        Metanorma::Generic.configure do |config|
          config.organization_name_short = organization_name_short
          config.organization_name_long = organization_name_long
          config.document_namespace = document_namespace
          config.docid_template = docid_template
          config.metadata_extensions = metadata_extensions
          config.stage_abbreviations = stage_abbreviations
          config.doctypes = doctypes
          config.default_doctype = default_doctype
          config.default_stage = default_stage
          config.termsdefs_titles = termsdefs_titles
          config.symbols_titles = symbols_titles
          config.normref_titles = normref_titles
          config.bibliography_titles = bibliography_titles
          config.committees = committees
          config.relations = relations
          config.i18nyaml = i18nyaml
          config.boilerplate = boilerplate
          config.published_stages = published_stages
        end
      end

      it "uses configuration options for organization and namespace" do
        FileUtils.rm_f "test.diagnostics.json"
        expect(strip_guid(Asciidoctor.convert(input,
                                              *GenericSpecHelpers::OPTIONS)))
          .to be_xml_equivalent_to(output)
        # the configured default stage is recognised by definition:
        # stage_abbreviations ∪ published_stages ∪ default_stage
        expect(diagnostics_text)
          .not_to include("is not a recognised status")
        expect(diagnostics_text)
          .to include("TC is not a recognised committee")
        expect(diagnostics_text)
          .to include("standard is not a legal document type: reverting to 'elephant'")
      end

      it "validates stage against flavour repertoire and docstage-valid" do
        FileUtils.rm_f "test.diagnostics.json"
        Asciidoctor.convert(
          input.sub(":docnumber:", ":docstage: bogus\n:docnumber:"), *GenericSpecHelpers::OPTIONS
        )
        expect(diagnostics_text)
          .to include("bogus is not a recognised status")
        finding = a_hash_including(
          "rule_id" => "generic.status", "message_ref" => "GENERIC_2",
          "params" => { "stage" => "bogus" }, "channel" => "generic",
          "severity" => 2, "policy" => "warning"
        )
        expect(JSON.parse(File.read("test.diagnostics.json"))["diagnostics"])
          .to include(finding)

        # a taste's stage repertoire (:docstage-valid:) supersedes the
        # flavour's own
        FileUtils.rm_f "test.diagnostics.json"
        Asciidoctor.convert(
          input.sub(":docnumber:",
                    ":docstage: draft\n:docstage-valid: draft, " \
                    "published\n:docnumber:"), *GenericSpecHelpers::OPTIONS
        )
        expect(diagnostics_text)
          .not_to include("is not a recognised status")

        FileUtils.rm_f "test.diagnostics.json"
        Asciidoctor.convert(
          input.sub(":docnumber:",
                    ":docstage: steady\n:docstage-valid: draft, " \
                    "published\n:docnumber:"), *GenericSpecHelpers::OPTIONS
        )
        expect(diagnostics_text)
          .to include("steady is not a recognised status")
      end

      it "internationalises with language; uses complex metadata extensions; docidentifier template with bibdata metadata" do
        Metanorma::Generic.configure do |config|
          config.organization_name_short = organization_name_short
          config.organization_name_long = organization_name_long
          config.document_namespace = document_namespace
          config.docid_template = docid_template_bibdata
          config.metadata_extensions = metadata_extensions1
          config.stage_abbreviations = stage_abbreviations
          config.doctypes = doctypes
          config.default_doctype = default_doctype
          config.default_stage = default_stage
          config.termsdefs_titles = termsdefs_titles
          config.symbols_titles = symbols_titles
          config.normref_titles = normref_titles
          config.bibliography_titles = bibliography_titles
          config.committees = committees
          config.relations = relations
          config.i18nyaml = i18nyaml1
          config.boilerplate = boilerplate1
        end
        output = File.read(fixture_path("metanorma/test_output.xml")) %
          { organization_name_short: organization_name_short,
            organization_name_long: organization_name_long,
            metadata_extensions_out: "<comment-period type='N1'><from>N2" \
                                     "</from><from>N3</from><to>N4</to></comment-period>" \
                                     "<security>Client Confidential</security>",
            document_namespace: document_namespace,
            docidentifier: "working-draft elephant 1000",
            stage_published: false,
            stage: "working-draft",
            workgroup1: "",
            workgroup2: "",
            version: Metanorma::Generic::VERSION }
        expect(strip_guid(Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS)))
          .to be_xml_equivalent_to(output)
      end

      it "configures committees, default values in docidentifier template with bibdata metadata" do
        Metanorma::Generic.configure do |config|
          config.metadata_extensions = metadata_extensions2
          config.default_stage = "approved"
          config.committee_types = ["workgroup", "committee"]
          config.docid_template = docid_template_bibdata
        end
        output = (File.read(fixture_path("metanorma/test_output.xml")) %
          { organization_name_short: organization_name_short,
            organization_name_long: organization_name_long,
            metadata_extensions_out: "<security>Client Confidential</security>",
            document_namespace: document_namespace,
            docidentifier: "approved elephant 1000",
            stage_published: true,
            stage: "approved",
            workgroup1: <<~XML,
              <subdivision type="Workgroup" subtype="C">
                 <name>WG</name>
                 <identifier>C 3</identifier>
                 <identifier type="full">C 3/A 1</identifier>
              </subdivision>
            XML
            workgroup2: <<~XML,
              <subdivision type="Workgroup" subtype="Ca">
                 <name>WGX</name>
                 <identifier>Ca 3.1</identifier>
                 <identifier type="full">Ca 3.1/B 1</identifier>
              </subdivision>
            XML
            version: Metanorma::Generic::VERSION })
          .sub('<identifier type="full">A 1</identifier>', "")
          .sub('<identifier type="full">B 1</identifier>', "")
        expect(strip_guid(Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS)))
          .to be_xml_equivalent_to(output)
      end

      it "gives the resolved docidentifier to boilerplate as bibdata.docidentifier" do
        dir = Dir.mktmpdir
        bp = File.join(dir, "boilerplate_bibdata.xml")
        File.write(bp, <<~XML)
          <boilerplate><legal-statement><clause><p id="docid-check">{% for d in bibdata.docidentifier %}[{{ d.content }}]{% endfor %}</p></clause></legal-statement></boilerplate>
        XML
        Metanorma::Generic.configure do |config|
          config.docid_template = docid_template_bibdata
          config.boilerplate = bp
        end
        out = Nokogiri::XML(Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS))
        expect(out.at("//*[@id = 'docid-check']").text)
          .to include("[working-draft elephant 1000]")
      ensure
        FileUtils.rm_rf dir
      end

      after do
        Metanorma::Generic.configure do |config|
          config.organization_name_short = Metanorma::Generic::Configuration.new.organization_name_short
          config.organization_name_long = Metanorma::Generic::Configuration.new.organization_name_long
          config.document_namespace = Metanorma::Generic::Configuration.new.document_namespace
          config.docid_template = Metanorma::Generic::Configuration.new.docid_template
          config.metadata_extensions = Metanorma::Generic::Configuration.new.metadata_extensions
          config.stage_abbreviations = Metanorma::Generic::Configuration.new.stage_abbreviations
          config.doctypes = Metanorma::Generic::Configuration.new.doctypes
          config.default_doctype = Metanorma::Generic::Configuration.new.default_doctype
          config.default_stage = Metanorma::Generic::Configuration.new.default_stage
          config.termsdefs_titles = Metanorma::Generic::Configuration.new.termsdefs_titles
          config.symbols_titles = Metanorma::Generic::Configuration.new.symbols_titles
          config.normref_titles = Metanorma::Generic::Configuration.new.normref_titles
          config.bibliography_titles = Metanorma::Generic::Configuration.new.bibliography_titles
          config.committees = Metanorma::Generic::Configuration.new.committees
          config.committee_types = Metanorma::Generic::Configuration.new.committee_types
          config.relations = Metanorma::Generic::Configuration.new.relations
          config.i18nyaml = Metanorma::Generic::Configuration.new.i18nyaml
          config.boilerplate = Metanorma::Generic::Configuration.new.boilerplate
          config.published_stages = Metanorma::Generic::Configuration.new.published_stages
        end
      end
    end
  end
end

RSpec.describe Metanorma::Generic do
  describe "stage validation" do
    it "recognises the default published stage without configuration" do
      Metanorma::Generic.configure do |config|
        config.stage_abbreviations = { draft: "draft" }
        config.default_stage = "draft"
      end
      input = <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :nodoc:
        :status: published

        == Clause
        Para
      INPUT
      FileUtils.rm_f "test.diagnostics.json"
      Asciidoctor.convert(input, *GenericSpecHelpers::OPTIONS)
      expect(diagnostics_text)
        .not_to include("is not a recognised status")
    end
  end
end
