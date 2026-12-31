require "spec_helper"

# B6 (metanorma/metanorma#1545): the legacy Word (.doc MHTML) converter is
# deleted. Word output is DOCX through Uniword (Metanorma::Docx).
RSpec.describe Metanorma::Presentation do
  let(:lib_files) do
    Dir.glob(File.expand_path("../../lib/**/*.rb", __dir__))
  end

  it "leaves no WordConvert reference in lib" do
    hits = lib_files.select do |f|
      File.read(f, encoding: "UTF-8").include?("WordConvert")
    end
    expect(hits).to be_empty
  end

  it "no longer defines the legacy Word converter classes" do
    expect([defined?(IsoDoc::WordConvert), defined?(IsoDoc::WordFunction),
            defined?(Metanorma::Generic::WordConvert)]).to all(be_nil)
  end
end
