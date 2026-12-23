require "spec_helper"
require "fileutils"
require_relative "support/helpers"

RSpec.describe Metanorma::Generic::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Generic::Processor)

  let(:processor) do
    registry.find_processor(:generic)
  end

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  context "configure processor" do
    before do
      FileUtils.rm_f(Metanorma::Generic::YAML_CONFIG_FILE)
    end

    after do
      FileUtils.rm_f(Metanorma::Generic::YAML_CONFIG_FILE)
    end

    it "registers output formats against metanorma" do
      output = <<~OUTPUT
        [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
      OUTPUT

      Metanorma::Generic.configuration = nil
      Metanorma::Generic.configure {}
      expect(Metanorma::Generic::Processor.new.output_formats.sort.to_s.strip)
        .to be_equivalent_to output.strip
    end

    it "sets output formats by configuration" do
      output = <<~OUTPUT
        [[:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
      OUTPUT

      yaml_content = { "formats" => %w(html pdf) }

      FileUtils.rm_f(Metanorma::Generic::YAML_CONFIG_FILE)
      File.new(Metanorma::Generic::YAML_CONFIG_FILE, "w+").tap do |file|
        file.puts(yaml_content.to_yaml)
      end.close

      Metanorma::Generic.configuration = nil
      Metanorma::Generic.configure {}
      expect(Metanorma::Generic::Processor.new.output_formats.sort.to_s.strip)
        .to be_equivalent_to output.to_s.strip

      Metanorma::Generic.configure do |config|
        config.formats = Metanorma::Generic::Configuration.new.formats
      end

      FileUtils.rm_f(Metanorma::Generic::YAML_CONFIG_FILE)
    end
  end

  context "when outputting DOCX" do
    let(:presxml) do
      <<~INPUT
        <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sections>
        <clause id="H" displayorder="1"><fmt-title>Scope heading</fmt-title>
          <p id="P">Scope paragraph</p>
        </clause>
        </sections>
        </iso-standard>
      INPUT
    end

    before { FileUtils.rm_f "test_generic.docx" }
    after { FileUtils.rm_f "test_generic.docx" }

    it "writes a DOCX zip for :docx" do
      processor.output(presxml, "test.xml", "test_generic.docx", :docx)
      expect(File.binread("test_generic.docx")).to start_with("PK")
    end

    it "uses the core DOCX converter, not Generic::WordConvert" do
      allow(IsoDoc::Generic::WordConvert).to receive(:new).and_call_original
      processor.output(presxml, "test.xml", "test_generic.docx", :docx)
      expect(IsoDoc::Generic::WordConvert).not_to have_received(:new)
    end
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Generic })
  end

  it "generates IsoDoc XML from a blank document" do
    input = <<~"INPUT"
      #{GenericSpecHelpers::ASCIIDOC_BLANK_HDR}
    INPUT

    output = <<~"OUTPUT"
          #{GenericSpecHelpers::BLANK_HDR}
          <sections> </sections>
      </metanorma>
    OUTPUT

    expect(strip_guid(processor
      .input_to_isodoc(input, nil)))
      .to be_xml_equivalent_to strip_guid(output)
  end

end
