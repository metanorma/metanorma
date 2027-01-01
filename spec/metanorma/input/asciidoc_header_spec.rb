# frozen_string_literal: true

require "spec_helper"

# The header region of an AsciiDoc file: its extraction reads only the
# header, ends at the body boundary, and can be passed forward so the
# header is not parsed again.
RSpec.describe Metanorma::Input::Asciidoc do
  subject(:asciidoc) { described_class.new }

  describe "#header" do
    it "stops at the body when the body has several paragraphs" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = <<~ADOC
        = Title
        :mn-document-class: iso

        == Scope
        First paragraph.

        Second paragraph.
      ADOC
      hdr, rest = asciidoc.header(input)

      expect(hdr).to eq("= Title\n:mn-document-class: iso\n")
      expect(rest).to eq("== Scope\nFirst paragraph.\n\nSecond paragraph.\n")
    end

    it "keeps leading blank lines and the doctitle and attributes" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = "\n= Title\n:mn-document-class: iso\n\nBody paragraph.\n"
      hdr, rest = asciidoc.header(input)

      expect(hdr).to eq("\n= Title\n:mn-document-class: iso\n")
      expect(rest).to eq("Body paragraph.\n")
    end

    it "stops before a headerless body after leading blank lines" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = "\n\nBody paragraph.\n\nAnother paragraph.\n"
      expect(asciidoc.header(input))
        .to eq(["\n", "Body paragraph.\n\nAnother paragraph.\n"])
    end

    it "keeps the author block before the attribute entries" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = <<~ADOC
        = Title
        Author Name
        v1.0, 2026-01-01

        :mn-document-class: iso
        :mn-output-extensions: xml,html

        Body paragraph.

        Another paragraph.
      ADOC
      hdr, rest = asciidoc.header(input)

      expect(hdr).to include("Author Name", ":mn-document-class: iso",
                             ":mn-output-extensions: xml,html")
      expect(rest).to eq("Body paragraph.\n\nAnother paragraph.\n")
    end

    it "keeps blank-separated attribute entries and comments" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = <<~ADOC
        = Title
        :mn-document-class: iso

        // flavor note
        :mn-output-extensions: xml,html

        == Scope
        Text.
      ADOC
      hdr, rest = asciidoc.header(input)

      expect(hdr).to include("// flavor note",
                             ":mn-output-extensions: xml,html")
      expect(rest).to eq("== Scope\nText.\n")
    end

    it "keeps continuation lines in the header" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = "= Title\n:remark: line one\n+\nline two\n\n== Scope\n"

      expect(asciidoc.header(input))
        .to eq(["= Title\n:remark: line one\n+\nline two\n", "== Scope\n"])
    end

    it "handles an attribute entry ending the file without a newline" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      input = "= Title\n:mn-a: 1\n\n:mn-b: 2"

      expect(asciidoc.header(input))
        .to eq(["= Title\n:mn-a: 1\n\n:mn-b: 2\n", ""])
    end
  end

  describe "passing a parsed header forward" do
    let(:input) { "= Title\n:mn-document-class: iso\n\nBody.\n" }

    it "extracts metanorma options from the given header" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      hdr = "= Title\n:mn-document-class: iho\n"

      expect(asciidoc.extract_metanorma_options(input, hdr))
        .to eq(type: "iho")
    end

    it "extracts Asciidoctor options from the given header" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      hdr = "= Title\n:header: Custom Header\n"

      opts = asciidoc.extract_options(input, hdr)

      expect(opts[:header]).to eq("Custom Header")
    end
  end
end
