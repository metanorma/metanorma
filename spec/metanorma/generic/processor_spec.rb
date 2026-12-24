require "spec_helper"
require "fileutils"
require "zip"
require_relative "support/helpers"

RSpec.describe Metanorma::Generic::Processor do
  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Generic::Processor)

  let(:processor) do
    registry.find_processor(:generic)
  end

  it "registers against metanorma" do
    expect(processor).not_to be_nil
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
        [[:doc, "docx"], [:html, "html"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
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

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Generic })
  end

  it "generates IsoDoc XML from a blank document" do
    input = <<~INPUT
      #{GenericSpecHelpers::ASCIIDOC_BLANK_HDR}
    INPUT

    output = <<~OUTPUT
          #{GenericSpecHelpers::BLANK_HDR}
          <sections> </sections>
      </metanorma>
    OUTPUT

    expect(strip_guid(processor
      .input_to_isodoc(input, nil)))
      .to be_xml_equivalent_to strip_guid(output)
  end

  # IsoDoc::Generic::WordConvert is deleted (metanorma/metanorma#1545):
  # :doc is another name for :docx, a DOCX package from the core converter,
  # always written as .docx (never as .doc).
  it "writes :doc as a .docx package through the core DOCX converter" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    outs = %w(test_generic.doc test_generic.docx)
    FileUtils.rm_f outs
    processor.output(<<~INPUT, "test_generic.xml", "test_generic.doc", :doc)
      <generic-standard xmlns="https://www.metanorma.org/ns/generic">
      <sections><clause id="A" displayorder="1"><fmt-title>Scope</fmt-title>
      <p id="B">Generic body text.</p></clause></sections>
      </generic-standard>
    INPUT
    expect(File.exist?("test_generic.doc")).to be false
    body = Zip::File.open("test_generic.docx") do |z|
      z.read("word/document.xml")
    end
    expect(body).to include("Generic body text.")
  ensure
    FileUtils.rm_f outs
  end
end
