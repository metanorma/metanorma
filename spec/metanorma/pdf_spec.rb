require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Standoc do
  it "process mn2pdf attributes" do
    node = moxml_tree("<fake/>").at("fake")
    node[Metanorma::Standoc::Base::FONTS_MANIFEST] =
      "passed/as/font/manifest/to/mn2pdf.jar"

    options = Metanorma::Standoc::Converter
      .new(:standoc, header_footer: true)
      .doc_extract_attributes(node)

    expect(options[:font_manifest])
      .to eq(node[Metanorma::Standoc::Base::FONTS_MANIFEST])
  end

  it "uses specified attributes in PDF" do
    FileUtils.rm_f "test.pdf"

    # Create a mock for Metanorma::Standoc::PdfConvert
    pdf_converter = double("PdfConvert")

    # Mock the convert method to avoid actual PDF generation
    allow(pdf_converter).to receive(:convert)

    rootdir = File.expand_path(
      File.join(
        File.dirname(__FILE__), "..", ".."
      ),
    )

    # Mock the PdfConvert class constructor to return our mock and capture the attributes
    expect(Metanorma::Standoc::PdfConvert).to receive(:new) do |attrs|
      # Verify that the attributes were correctly extracted and passed
      expect(attrs[:pdfencrypt]).to eq "true"
      expect(attrs[:pdfencryptionlength]).to eq "128"
      expect(attrs[:pdfuserpassword]).to eq "user-pass"
      expect(attrs[:pdfownerpassword]).to eq "owner-pass"
      expect(attrs[:pdfallowcopycontent]).to eq "true"
      expect(attrs[:pdfalloweditcontent]).to eq "true"
      expect(attrs[:pdfallowfillinforms]).to eq "true"
      expect(attrs[:pdfallowassembledocument]).to eq "true"
      expect(attrs[:pdfalloweditannotations]).to eq "true"
      expect(attrs[:pdfallowprint]).to eq "true"
      expect(attrs[:pdfallowprinthq]).to eq "true"
      expect(attrs[:pdfencryptmetadata]).to eq "true"
      expect(attrs[:pdfallowaccesscontent]).to eq "true"
      expect(attrs[:pdfportfolio]).to eq "true"
      expect(attrs[:pdfkeystore]).to eq "a"
      expect(attrs[:pdfkeystorepassword]).to eq "b"
      expect(attrs[:fonts]).to eq "Zapf Chancery"
      expect(attrs[:pdfstylesheet]).to eq File.join(rootdir,
                                                    "spec/assets/pdf.scss")
      expect(attrs[:pdfstylesheet_override]).to eq File.join(rootdir,
                                                             "spec/assets/pdf-override.css")
      expect(attrs[:fontlicenseagreement]).to eq "true"

      # Return the mock converter
      pdf_converter
    end.exactly(3).times

    warn "\n\nFirst batch"

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :script: Hans
      :body-font: Zapf Chancery
      :fonts: Zapf Chancery
      :header-font: Comic Sans
      :monospace-font: Andale Mono
      :pdf-stylesheet: spec/assets/pdf.scss
      :pdf-stylesheet-override: spec/assets/pdf-override.css
      :pdf-encrypt: true
      :pdf-encryption-length: 128
      :pdf-user-password: user-pass
      :pdf-owner-password: owner-pass
      :pdf-allow-copy-content: true
      :pdf-allow-edit-content: true
      :pdf-allow-fill-in-forms: true
      :pdf-allow-assemble-document: true
      :pdf-allow-edit-annotations: true
      :pdf-allow-print: true
      :pdf-allow-print-hq: true
      :pdf-allow-access-content: true
      :pdf-encrypt-metadata: true
      :pdf-portfolio: true
      :pdfkeystore: a
      :pdfkeystorepassword: b
      :pdf-portfolio: true
      :font-license-agreement: true

      == Level 1

      === Level 2

      ==== Level 3
    INPUT

    warn "\n\nSecond batch"

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :script: Hans
      :body-font: Zapf Chancery
      :fonts: Zapf Chancery
      :header-font: Comic Sans
      :monospace-font: Andale Mono
      :pdfstylesheet: spec/assets/pdf.scss
      :pdfstylesheet-override: spec/assets/pdf-override.css
      :pdfencrypt: true
      :pdfencryptionlength: 128
      :pdfuserpassword: user-pass
      :pdfownerpassword: owner-pass
      :pdfallowcopycontent: true
      :pdfalloweditcontent: true
      :pdfallowfillinforms: true
      :pdfallowassembledocument: true
      :pdfalloweditannotations: true
      :pdfallowprint: true
      :pdfallowprinthq: true
      :pdfallowaccesscontent: true
      :pdfencryptmetadata: true
      :pdfportfolio: true
      :pdfkeystore: a
      :pdfkeystorepassword: b
      :fontlicenseagreement: true

      == Level 1

      === Level 2

      ==== Level 3
    INPUT

    warn "\n\nThird batch"

    Asciidoctor.convert(<<~INPUT, *OPTIONS)
      = Document title
      Author
      :docfile: test.adoc
      :novalid:
      :script: Hans
      :body-font: Zapf Chancery
      :fonts: Zapf Chancery
      :header-font: Comic Sans
      :monospace-font: Andale Mono
      :pdfstylesheet: spec/assets/pdf.scss
      :pdfstylesheet_override: spec/assets/pdf-override.css
      :pdfencrypt: true
      :pdfencryption-length: 128
      :pdfuser-password: user-pass
      :pdfowner-password: owner-pass
      :pdfallow-copy-content: true
      :pdfallow-edit-content: true
      :pdfallow-fill-in-forms: true
      :pdfallow-assemble-document: true
      :pdfallow-edit-annotations: true
      :pdfallow-print: true
      :pdfallow-print-hq: true
      :pdfallow-access-content: true
      :pdfencrypt-metadata: true
      :pdfportfolio: true
      :pdfkeystore: a
      :pdfkeystorepassword: b
      :font-license-agreement: true

      == Level 1

      === Level 2

      ==== Level 3
    INPUT
  end
end
