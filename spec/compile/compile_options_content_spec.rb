# frozen_string_literal: true

require_relative "../spec_helper"

# Options extracted directly from processed AsciiDoc source, without a
# Tempfile round-trip, and the header forwarded between the compile
# stages.
RSpec.describe "compile options from processed content" do # rubocop:disable RSpec/DescribeClass
  let(:compile) { Metanorma::Compile.new }

  def metanorma_content
    <<~ADOC
      = Probe
      :mn-document-class: iso
      :mn-output-extensions: xml,html
      :mn-keep-asciimath:
      :novalid:

      First paragraph.

      Second paragraph with :not-an-attribute: text.
    ADOC
  end

  describe "#extract_options_from_content" do
    it "extracts the metanorma options from the processed source" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      opts = compile.extract_options_from_content(
        metanorma_content, { extension_keys: nil }
      )

      expect(opts).to include(
        extension_keys: %i[xml html],
        format: :asciidoc,
        fontlicenseagreement: "no-install-fonts",
        novalid: true,
      )
      expect(opts).not_to have_key(:filename)
    end

    it "lets command-line extensions win over the document's" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      opts = compile.extract_options_from_content(
        metanorma_content, { extension_keys: [:doc] }
      )

      expect(opts[:extension_keys]).to eq([:doc])
    end

    it "resolves no directory-relative paths a second time" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      content = "= Probe\n:mn-relaton-output-file: out.rxl\n\nBody.\n"

      opts = compile.extract_options_from_content(
        content, { extension_keys: nil }
      )

      expect(opts).not_to have_key(:relaton)
    end

    it "reads the header passed forward" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      opts = compile.send(:options_in_content, "Body only.\n",
                          header: "= Probe\n:mn-output-extensions: pdf\n")

      expect(opts[:extensions]).to eq("pdf")
    end
  end

  describe "#extract_xml_options" do
    it "does not parse AsciiDoc content as XML" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      content = "= Title\n:mn-output-extensions: xml\n\n" \
                "A body paragraph.\n"

      expect(compile.extract_xml_options(content))
        .not_to have_key(:extensions)
    end
  end

  describe "#update_options_after_preprocessing" do
    it "extracts options from the processed string with the forwarded header" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      options = { extension_keys: nil, filename: "probe.adoc" }
      header = "= Probe\n:mn-output-extensions: xml,html\n:novalid:\n"

      compile.update_options_after_preprocessing(
        metanorma_content, options, header
      )

      expect(options).to include(
        extension_keys: %i[xml html],
        filename: "probe.adoc",
        novalid: true,
      )
      expect(options).not_to have_key(:relaton)
    end
  end

  describe "#process_input_adoc_hdr" do
    it "adds injected attributes to the header, not the body" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      file = "= Title\n:mn-document-class: iso\n\n" \
             "First paragraph.\n\nSecond paragraph.\n"

      processed = compile.process_input_adoc_hdr(file, { novalid: true })

      expect(processed).to start_with(
        "= Title\n:mn-document-class: iso\n:novalid:\n\n",
      )
      expect(processed).to end_with(
        "First paragraph.\n\nSecond paragraph.\n",
      )
    end
  end
end
