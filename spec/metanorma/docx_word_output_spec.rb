# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "base64"

# :doc and :docx of standoc and generic are written by Metanorma::Docx
# (metanorma/metanorma#1930), with the header, footer and logo the legacy
# .doc showed.
RSpec.describe "Word output of standoc and generic" do
  include DocxReader

  # a 1x1 PNG
  PIXEL = Base64.decode64(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+A8AAQUB" \
    "AScY42YAAAAASUVORK5CYII=",
  )

  around do |example|
    configuration = Metanorma::Generic.configuration
    Metanorma::Generic.configuration = Metanorma::Generic::Configuration.new
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  ensure
    Metanorma::Generic.configuration = configuration
  end

  def presxml
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard">
          <title language="en" type="main">Doc title</title>
          <docidentifier primary="true" type="Acme">Acme 1000</docidentifier>
          <contributor><role type="publisher"/><organization>
            <name>Acme Corp.</name><abbreviation>Acme</abbreviation>
          </organization></contributor>
          <language current="true">en</language>
          <copyright><from>2021</from></copyright>
        </bibdata>
        <preface><foreword id="f" displayorder="2">
          <fmt-title id="t0" depth="1">Foreword</fmt-title><p>Before.</p>
        </foreword></preface>
        <sections><clause id="c1" displayorder="3">
          <fmt-title id="t1" depth="1">1. Scope</fmt-title><p>Scope text.</p>
        </clause></sections>
      </metanorma>
    XML
  end

  def file(name, content = nil)
    path = File.join(@dir, name)
    File.binwrite(path, content) if content
    path
  end

  # The processor's output of +format+ asked into +name+.
  def write(processor, format, name: "out.docx", **options)
    input = file("in.presentation.xml", presxml)
    processor.new.output(nil, input, file(name), format, options)
    file("out.docx")
  end

  def rights
    "© Acme Corp. 2021 – All rights reserved"
  end

  [Metanorma::Standoc::Processor, Metanorma::Generic::Processor]
    .each do |processor|
    describe processor do
      %i[doc docx].each do |format|
        it "writes a DOCX package with the content for :#{format}" do
          allow(IsoDoc::WordConvert).to receive(:new).and_call_original
          allow(IsoDoc::Generic::WordConvert).to receive(:new)
            .and_call_original

          path = write(processor, format)

          expect(File.binread(path, 2)).to eq "PK"
          expect(docx_body_text(path)).to include("Before.", "Scope text.")
          expect(IsoDoc::WordConvert).not_to have_received(:new)
          expect(IsoDoc::Generic::WordConvert).not_to have_received(:new)
        end
      end

      it "writes a .docx file when a .doc name is asked" do
        write(processor, :doc, name: "out.doc")

        expect(Dir.children(@dir))
          .to contain_exactly("in.presentation.xml", "out.docx")
      end

      it "offers :doc and :docx under the .docx extension" do
        expect(processor.new.output_formats)
          .to include(doc: "docx", docx: "docx")
      end

      it "generates :docx from presentation XML" do
        expect(processor.new.use_presentation_xml(:docx)).to be true
      end
    end
  end

  it "adds no :docx format to a flavour that declares its own" do
    flavour = Class.new(Metanorma::Generic::Processor) do
      def output_formats
        super.except(:doc)
      end
    end

    expect(flavour.new.output_formats.keys).not_to include(:doc, :docx)
  end

  it "shows no header, footer or page number for standoc, as the .doc did" do
    path = write(Metanorma::Standoc::Processor, :docx)

    expect(docx_furniture(path, 0).values).to all(be_empty)
    expect(docx_furniture(path, 1).values).to all(be_empty)
  end

  it "words the generic header and footer as the .doc did" do
    path = write(Metanorma::Generic::Processor, :docx)

    expect(docx_furniture(path)).to eq(
      "default header" => ["|Acme Acme 1000:2021"],
      "even header" => ["Acme Acme 1000:2021"],
      "default footer" => ["#{rights}|{PAGE}"],
      "even footer" => ["{PAGE}|#{rights}"],
      "first header" => [rights],
      "first footer" => [],
    )
    expect(docx_images(path)).to be_empty
  end

  context "with a configured Word header and cover page" do
    # The parts and field markup of a flavour's header.html
    def header_template
      <<~HTML
        <html><body>
        <div style='mso-element:header' id=h1>
        <p class=MsoHeader>Cover of {{ agency }}</p></div>
        <div style='mso-element:header' id=eh2>
        <p class=MsoHeader align=left style='text-align:left'>Even {{ docnumber }}</p></div>
        <div style='mso-element:header' id=h2>
        <p class=MsoHeader align=right style='text-align:right'>Odd&nbsp;{{ docnumber }}</p></div>
        <div style='mso-element:footer' id=ef2>
        <p class=MsoFooter><!--[if supportFields]><span
        style='mso-element:field-begin'></span> PAGE \\* MERGEFORMAT <span
        style='mso-element:field-separator'></span><![endif]--><span>ii</span><!--[if supportFields]><span
        style='mso-element:field-end'></span><![endif]--><span style='mso-tab-count:
        1'>      </span>{{ docyear }}</p></div>
        <div style='mso-element:footer' id=f2>
        <p class=MsoFooter>{{ docyear }}<span style='mso-tab-count:1'>    </span><span
        style='mso-element:field-begin'></span> PAGE <span
        style='mso-element:field-separator'></span>iii<span
        style='mso-element:field-end'></span></p></div>
        </body></html>
      HTML
    end

    def configured
      {
        "default header" => ["|Odd Acme 1000"],
        "even header" => ["Even Acme 1000"],
        "default footer" => ["2021|{PAGE}"],
        "even footer" => ["{PAGE}|2021"],
        "first header" => ["Cover of Acme"],
        "first footer" => [],
      }
    end

    before do
      Metanorma::Generic.configuration.header =
        file("header.html", header_template)
    end

    it "takes the header and footer from the configured template" do
      path = write(Metanorma::Generic::Processor, :docx)

      expect(docx_furniture(path)).to eq configured
      expect(docx_images(path)).to be_empty
    end

    it "takes the header template a document names" do
      Metanorma::Generic.configuration.header = nil
      file("own.html", header_template)

      path = write(Metanorma::Generic::Processor, :docx, header: "own.html")

      expect(docx_furniture(path)).to eq configured
    end

    it "draws the logo the configured cover page shows" do
      Metanorma::Generic.configuration.logo_path = file("logo.png", PIXEL)
      Metanorma::Generic.configuration.wordcoverpage =
        file("cover.html", '<p><img src="{{ logo }}" width="80"/></p>')

      path = write(Metanorma::Generic::Processor, :docx)

      expect(docx_images(path).size).to eq 1
    end

    it "draws a logo the cover page holds as a data URI" do
      src = "data:image/png;base64,#{Base64.strict_encode64(PIXEL)}"
      Metanorma::Generic.configuration.wordcoverpage =
        file("cover.html", %(<p><img src="#{src}"/></p>))

      path = write(Metanorma::Generic::Processor, :docx)

      expect(docx_images(path).size).to eq 1
    end
  end

  # the combined Word file of a collection needs the legacy converter
  it "warns that a collection gets no combined Word document" do
    renderer = Metanorma::Collection::Renderer.allocate
    allow(renderer).to receive(:docconv)
      .and_return(Metanorma::Standoc::Processor.new.docx_converter)
    allow(Metanorma::Util).to receive(:log)

    renderer.docconv_convert(file("collection.presentation.xml"))

    expect(Metanorma::Util).to have_received(:log)
      .with(/no combined Word document/, :warning)
    expect(Dir.children(@dir)).to be_empty
  end

  describe "compile" do
    def compile(type, extensions)
      source = file("test.adoc", <<~ADOC)
        = Document title
        Author
        :novalid:
        :no-isobib:

        == Scope

        Scope text.
      ADOC
      Metanorma::Compile.new.compile(source, type:, agree_to_terms: true,
                                             extension_keys: extensions,
                                             install_fonts: false)
    end

    %i[standoc generic].each do |type|
      it "writes the .docx when only :docx is requested for #{type}" do
        compile(type, [:docx])

        expect(docx_body_text(file("test.docx"))).to include("Scope text.")
        expect(File.exist?(file("test.doc"))).to be false
      end
    end

    it "writes the one file once when :doc and :docx are both wanted" do
      allow(Metanorma::Docx).to receive(:convert).and_call_original

      compile(:standoc, %i[doc docx])

      expect(Metanorma::Docx).to have_received(:convert).once
      expect(docx_body_text(file("test.docx"))).to include("Scope text.")
    end
  end

  describe "Asciidoctor conversion" do
    %i[standoc generic].each do |backend|
      it "writes a .docx beside the source for #{backend}" do
        source = <<~ADOC
          = Document title
          Author
          :docfile: test.adoc
          :novalid:
          :no-pdf:
          :no-isobib:

          == Scope

          Scope text.
        ADOC

        # the outputs are written to the working folder
        Dir.chdir(@dir) do
          Asciidoctor.convert(source, backend:, header_footer: true,
                                      agree_to_terms: true)
        end

        expect(docx_body_text(file("test.docx"))).to include("Scope text.")
        expect(File.exist?(file("test.doc"))).to be false
      end
    end
  end
end
