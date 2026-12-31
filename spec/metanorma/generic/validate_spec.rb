require "spec_helper"
require "metanorma/generic"

RSpec.describe Metanorma::Generic do
  it "does not issue doctype warning if doctype not supplied" do
    Metanorma::Generic.configure do |config|
      config.default_doctype = "pizza"
      config.doctypes = { "default" => "A", "standard" => "B" }
    end
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :doctype: pizza
    INPUT
    FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(input, backend: :generic, header_footer: true)
    expect(diagnostics_text)
      .to include("is not a legal document type: reverting to")

    Metanorma::Generic.configure do |config|
      config.default_doctype = "pizza"
      config.doctypes = { "default" => "A", "standard" => "B" }
    end
    input = <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
    INPUT
    FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(input, backend: :generic, header_footer: true)
    expect(diagnostics_text)
      .not_to include("is not a legal document type: reverting to")
  end

  describe "schema validation" do
    let(:foreword) { "Foreword text.\n\n" }
    let(:body) { "== Clause\n\nText.\n" }
    let(:input) do
      <<~INPUT
        = Document title
        Author
        :docfile: test.adoc
        :no-isobib:

        #{foreword}#{body}

        [bibliography]
        == Bibliography
      INPUT
    end

    def schema_errors
      FileUtils.rm_f "test.diagnostics.json"
      Asciidoctor.convert(input, backend: :generic, header_footer: true)
      diagnostics_text.lines.grep(/^rng:/)
    end

    def validator
      conv = Metanorma::Generic::Converter.new(:generic, {})
      Metanorma::Generic::Validate.new(conv)
    end

    context "with options the shared schema has gained" do
      let(:body) do
        <<~BODY
          [%untitled]
          == Clause

          [boxed]
          . One

          [.nobullet]
          * Two
        BODY
      end

      it "reports no error" do
        expect(schema_errors).to eq([])
      end
    end

    context "without the preface that generic requires" do
      let(:foreword) { "" }

      it "reports the missing preface" do
        expect(schema_errors).not_to be_empty
      end
    end

    it "validates a fragment against the shared schema" do
      results = ['<update-unit unit="B-400"></update-unit>', "<update-unit><fred/></update-unit>"]
        .map { |xml| validator.validate_document_fragment(xml).first }
      expect(results).to eq([true, false])
    end

    it "uses the schema file a taste names" do
      allow(Metanorma::Generic.configuration)
        .to receive(:validate_rng_file).and_return("/taste/own.rng")
      expect(validator.schema_location).to eq("/taste/own.rng")
    end
  end
end
