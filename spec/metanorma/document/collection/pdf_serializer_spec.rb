# frozen_string_literal: true

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
require_relative "../../../support/site_model_spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe Metanorma::Document::SiteModel::PdfSerializer do
  let(:collection) { Metanorma::Document::Collection }
  let(:site_model) { Metanorma::Document::SiteModel }
  let(:route) do
    site_model::Route.new(
      path: "/report.pdf", file_path: "report.pdf", title: "Report",
      entry_ids: ["doc-1"]
    )
  end
  let(:entry) do
    site_model::ViewEntry.new(
      id: "doc-1",
      route: "/report.pdf",
      title: "Document One",
      numbering: "1",
      payload: collection::PayloadReference.new(
        family: "metanorma-document", ref: "documents/doc#section-1",
      ),
      content: site_model::Content.new(
        media_type: "text/html",
        html: "<p>Hello PDF</p>",
        text: "Hello PDF",
      ),
    )
  end
  let(:model) do
    site_model.new(routes: [route], view_entries: [entry])
  end

  def write_stylesheet(dir)
    path = File.join(dir, "print.xsl")
    File.write(path, <<~XSL)
      <xsl:stylesheet version="1.0"
        xmlns:xsl="http://www.w3.org/1999/XSL/Transform"/>
    XSL
    path
  end

  it "emits a binary PDF per route and resolves fragment sources" do
    Dir.mktmpdir("pdf-serializer") do |dir|
      xsl = write_stylesheet(dir)
      xml = File.join(dir, "doc.presentation.xml")
      File.write(xml, "<metanorma/>")
      serializer = described_class.new(
        model,
        stylesheet: xsl,
        presentation_xmls: { "documents/doc" => xml },
      )

      expect(serializer.sources_for(route)).to eq([xml])
      result = serializer.emit

      expect(result).to be_valid
      expect(result.diagnostics).to be_empty
      expect(result.files.length).to eq(1)
      file = result.files.first
      expect(file.path).to eq("report.pdf")
      expect(file.media_type).to eq("application/pdf")
      expect(file.checksum).to match(/\A[0-9a-f]{64}\z/)
      expect(file.content.byteslice(0, 5)).to eq("%PDF-")
    end
  end

  it "resolves presentation XML files from payload roots" do
    Dir.mktmpdir("pdf-payload-roots") do |dir|
      xsl = write_stylesheet(dir)
      root = File.join(dir, "compiled", "doc")
      FileUtils.mkdir_p(root)
      xml = File.join(root, "document.presentation.xml")
      File.write(xml, "<metanorma/>")
      serializer = described_class.new(
        model,
        stylesheet: xsl,
        payload_roots: { "documents/doc" => root },
      )

      expect(serializer.sources_for(route)).to eq([xml])
    end
  end

  it "warns when the stylesheet or presentation XML source is missing" do
    result = described_class.new(model).emit

    expect(result).to be_valid
    codes = result.diagnostics.map(&:code)
    expect(codes).to include("missing_pdf_stylesheet", "missing_pdf_source")
    expect(result.diagnostics.map(&:severity)).to all(eq("warning"))
    expect(result.files.length).to eq(1)
    expect(result.files.first.content.byteslice(0, 5)).to eq("%PDF-")
  end

  it "reports renderer failures as errors without emitting files" do
    Dir.mktmpdir("pdf-renderer-error") do |dir|
      xsl = write_stylesheet(dir)
      serializer = described_class.new(
        model,
        stylesheet: xsl,
        renderer: ->(**) { raise "boom" },
      )
      result = serializer.emit

      expect(result).not_to be_valid
      expect(result.error_codes).to include("pdf_render_error")
      expect(result.files).to be_empty
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations, RSpec/MultipleMemoizedHelpers
