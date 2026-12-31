require "spec_helper"
require "metanorma/gem_tasks"

# Metanorma/mxg #65 Phase 6A/7: the IsoDoc body is dissolved. The
# presentation pipeline lives in Metanorma::Presentation, the XSL-FO/PDF
# converter and base stylesheet in Metanorma::Output, the Rake task and
# spec helpers in Metanorma. No lib file requires "isodoc".
RSpec.describe "removed legacy IsoDoc package" do
  let(:root) { File.expand_path("../..", __dir__) }

  def lib_files
    Dir.glob(File.join(root, "lib/**/*.rb"))
  end

  it "deletes lib/isodoc.rb and lib/isodoc/" do
    expect(File.exist?(File.join(root, "lib/isodoc.rb"))).to be(false)
    expect(File.exist?(File.join(root, "lib/isodoc"))).to be(false)
  end

  it "no longer defines the IsoDoc namespace" do
    expect(defined?(IsoDoc)).to be_nil
  end

  it "has no lib file requiring isodoc" do
    hits = lib_files.select do |f|
      File.read(f, encoding: "UTF-8").match?(/require\s*\(?\s*["']isodoc/)
    end
    expect(hits).to be_empty
  end

  it "keeps the PDF converter and base stylesheet under Metanorma::Output" do
    expect(Metanorma::Standoc::PdfConvert.superclass)
      .to be(Metanorma::Output::XslfoConvert)
    expect(Metanorma::Generic::PdfConvert.superclass)
      .to be(Metanorma::Output::XslfoConvert)
    expect(File.exist?(File.join(root, "lib/metanorma/output/base.standard.xsl")))
      .to be(true)
    expect(File.exist?(File.join(root, "lib/metanorma/output/xslfo_convert.rb")))
      .to be(true)
  end

  it "keeps GemTasks and the Canon guard under Metanorma" do
    expect(Metanorma::GemTasks.respond_to?(:install)).to be(true)
    expect(defined?(Metanorma::SpecHelpers::CanonHtmlInputGuard)).not_to be_nil
    expect(File.exist?(File.join(root, "lib/metanorma/gem_tasks.rb")))
      .to be(true)
  end
end
