require "spec_helper"
require "fileutils"

RSpec.describe Metanorma::Compile do
  let(:outputs) do
    %w(xml presentation.xml docx doc html rxl relaton.xml err)
      .map { |e| "spec/assets/test.#{e}" }
      .push("spec/assets/test.asciidoc.log.txt")
  end

  before { FileUtils.rm_f(outputs) }
  after { FileUtils.rm_f(outputs) }

  %i[standoc generic].each do |flavor|
    context "when only :docx is requested for #{flavor}" do
      before do
        allow(IsoDoc::WordConvert).to receive(:new).and_call_original
        allow(IsoDoc::Generic::WordConvert).to receive(:new)
          .and_call_original
        described_class.new.compile(
          "spec/assets/test.adoc", type: flavor, extension_keys: [:docx],
                                   agree_to_terms: true
        )
      end

      it "generates the presentation XML first" do
        expect(File.exist?("spec/assets/test.presentation.xml")).to be true
      end

      it "writes a DOCX zip" do
        expect(File.binread("spec/assets/test.docx")).to start_with("PK")
      end

      it "writes the document content into the DOCX body" do
        body = Zip::File.open("spec/assets/test.docx") do |zip|
          zip.read("word/document.xml")
        end
        expect(body).to include("Scope")
      end

      it "writes no legacy .doc" do
        expect(File.exist?("spec/assets/test.doc")).to be false
      end

      it "never instantiates WordConvert" do
        expect(IsoDoc::WordConvert).not_to have_received(:new)
      end
    end
  end
end
