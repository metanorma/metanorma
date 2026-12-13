# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "support/helpers"

RSpec.describe Metanorma::Generic do
  it "has a version number" do
    expect(Metanorma::Generic::VERSION).not_to be nil
  end

  describe "#configuration" do
    it "has `configuration` attribute accessable" do
      expect(Metanorma::Generic.configuration)
        .to(be_instance_of(Metanorma::Generic::Configuration))
    end

    context "YAML config support" do
      subject(:config) { Metanorma::Generic::Configuration.new }

      logoloc = File.join(
        File.expand_path(File.join(File.dirname(__FILE__), "..", "..", "..")),
      )

      let(:config_file_name) { Metanorma::Generic::YAML_CONFIG_FILE }
      let(:organization_name_short) { "Test" }
      let(:organization_name_long) { "Test Corp." }
      let(:document_namespace) { "https://example.com/" }
      let(:boilerplate) do
        { "en" => "lib/isodoc/bipm/i18n-en.yaml",
          "fr" => "lib/isodoc/bipm/i18n-fr.yaml" }
      end
      let(:logo_path) { "" }
      let(:logo_paths) do
        ["lib/isodoc/bipm/html/logo.png", "lib/isodoc/bipm/html/logo1.png"]
      end
      let(:boilerplate1) do
        { "en" => File.join(logoloc, "lib/isodoc/bipm/i18n-en.yaml"),
          "fr" => File.join(logoloc, "lib/isodoc/bipm/i18n-fr.yaml") }
      end
      let(:logo_paths1) do
        [File.join(logoloc, "lib/isodoc/bipm/html/logo.png"),
         File.join(logoloc, "lib/isodoc/bipm/html/logo1.png")]
      end
      let(:fonts_manifest) do
        { "TeXGyreChorus" => ["Regular"] }
      end
      let(:yaml_content) do
        {
          "organization_name_short" => organization_name_short,
          "organization_name_long" => organization_name_long,
          "document_namespace" => document_namespace,
          "boilerplate" => boilerplate,
          "logo_paths" => logo_paths,
          "logo_path" => logo_path,
          "fonts_manifest" => fonts_manifest,
        }
      end

      before do
        File.new(config_file_name, "w+").tap do |file|
          file.puts(yaml_content.to_yaml)
        end.close
      end

      after do
        FileUtils.rm_f(config_file_name)
      end

      it "checks for metnorma.yml file and if it finds one, use its values" do
        expect(config.organization_name_short).to eq(organization_name_short)
        expect(config.organization_name_long).to eq(organization_name_long)
        expect(config.document_namespace).to eq(document_namespace)
        expect(config.boilerplate).to eq(boilerplate1)
        expect(config.logo_paths).to eq(logo_paths1)
        expect(config.logo_path).to eq(logo_path)
        expect(config.fonts_manifest).to eq(fonts_manifest)
      end
    end

    context "sparse customize config file" do
      # A customize metanorma.yml (the :customize: document attribute) is
      # sparse: it names only the values the taste overrides. Reading it
      # must leave every attribute it does not name at the value the base
      # flavour already carries (metanorma-taste#252: the iala customize
      # file nil-ed the iho htmlintropage and validate_rng_file, dropping
      # the flavour into the generic HTML intro page and disabling
      # schema validation).
      subject(:config) { Metanorma::Generic::Configuration.new }

      let(:customize_dir) { Dir.mktmpdir("customize") }
      let(:customize_file) { File.join(customize_dir, "metanorma.yml") }
      let(:customize_content) do
        {
          "htmlcoverpage" => "cover.html",
          "standardstylesheet" => nil,
        }
      end

      before do
        config.htmlintropage = "base-intro.html"
        config.validate_rng_file = "base-schema.rng"
        config.standardstylesheet = "base-stylesheet.scss"
        File.write(customize_file, customize_content.to_yaml)
      end

      after { FileUtils.rm_rf(customize_dir) }

      it "keeps attributes the customize file does not name" do
        config.set_default_values_from_yaml_file(customize_file)

        expect(config.htmlintropage).to eq("base-intro.html")
        expect(config.validate_rng_file).to eq("base-schema.rng")
      end

      it "applies the attributes the customize file names" do
        config.set_default_values_from_yaml_file(customize_file)

        expect(config.htmlcoverpage)
          .to(eq(File.join(customize_dir, "cover.html")))
      end

      it "clears attributes the customize file names with a null value" do
        config.set_default_values_from_yaml_file(customize_file)

        expect(config.standardstylesheet).to be_nil
      end
    end

    context "default attributes" do
      subject(:config) { Metanorma::Generic.configuration }
      let(:default_organization_name_short) { "Acme" }
      let(:default_organization_name_long) { "Acme Corp." }
      let(:default_document_namespace) do
        "https://www.metanorma.org/ns/standoc"
      end

      it "sets default atrributes" do
        expect(config.organization_name_short)
          .to(eq(default_organization_name_short))
        expect(config.organization_name_long)
          .to(eq(default_organization_name_long))
      end

      it "processes docidentifier override" do
        input = <<~INPUT
          = Document title
          Author
          :docfile: test.adoc
          :nodoc:
          :novalid:
          :no-isobib:
          :docidentifier: OVERRIDE
          :docnumber: 1000
          :doctype: standard
        INPUT
        output = <<~OUTPUT
          <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="generic">
            <bibdata type="standard">
              <title language="en" type="main">Document title</title>
              <docidentifier primary="true" type="Acme">OVERRIDE</docidentifier>
              <docnumber>1000</docnumber>
              <contributor>
                <role type="author"/>
                <organization>
                  <name>Acme Corp.</name>
                  <abbreviation>Acme</abbreviation>
                </organization>
              </contributor>
              <contributor>
                <role type="publisher"/>
                <organization>
                  <name>Acme Corp.</name>
                  <abbreviation>Acme</abbreviation>
                </organization>
              </contributor>
              <language>en</language>
              <script>Latn</script>
              <status>
                <stage>published</stage>
              </status>
              <copyright>
                <from>#{Date.today.year}</from>
                <owner>
                  <organization>
                    <name>Acme Corp.</name>
                    <abbreviation>Acme</abbreviation>
                  </organization>
                </owner>
              </copyright>
              <ext>
                <doctype>standard</doctype>
                <flavor>generic</flavor>
              </ext>
            </bibdata>
            <sections/>
          </metanorma>
        OUTPUT
        xml = Nokogiri::XML(Asciidoctor.convert(input, backend: :generic,
                                                       header_footer: true))
        xml.at("//xmlns:metanorma-extension").remove
        xml.at("//xmlns:metanorma/@version").remove
        expect(strip_guid(xml.to_xml))
          .to be_xml_equivalent_to strip_guid(output)
      end
    end

    context "attribute setters" do
      subject(:config) { Metanorma::Generic.configuration }
      let(:organization_name_short) { "Test" }
      let(:organization_name_long) { "Test Corp." }
      let(:document_namespace) { "https://example.com/" }

      it "sets atrributes" do
        Metanorma::Generic.configure do |config|
          config.organization_name_short = organization_name_short
          config.organization_name_long = organization_name_long
          config.document_namespace = document_namespace
        end
        expect(config.organization_name_short).to eq(organization_name_short)
        expect(config.organization_name_long).to eq(organization_name_long)
        expect(config.document_namespace).to eq(document_namespace)
      end
    end
  end
end
