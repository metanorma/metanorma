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

    it "collapses final newlines but keeps spaces and paragraph breaks" do
      body = "== Scope\nFirst.\n\n\nCafé  \n"
      expect(asciidoc.header("= T\n\n#{body}\n\n").last).to eq(body)
    end

    it "leaves an unterminated body without a final newline" do
      body = "== Scope\nFirst.\n\nSecond."
      expect(asciidoc.header("= T\n\n#{body}").last).to eq(body)
    end

    it "retains the final newline when only the header is present" do
      expect(asciidoc.header("= T\n:novalid:\n\n").last).to eq("\n")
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

    it "ends before a body include directly after the last attribute" do
      header = "= Title\n:mn-document-class: standoc\n:novalid:\n"
      body = "include::body.adoc[]\n"
      expect(asciidoc.header(header + body)).to eq([header, body])
    end

    it "keeps attributes interleaved with author and revision lines" do
      header = "= Title\n:docnumber: 1\nAuthor Name\n:lang: en\n" \
               "v1.0, 2026-01-01\n:mn-document-class: standoc\n:novalid:\n"
      body = "include::body.adoc[]\n"
      expect(asciidoc.header(header + body)).to eq([header, body])
    end

    it "finds the flavor after a continued attribute and an author" do
      input = "= Title\n:description: foo \\\nbar\n// note\nAuthor Name\n" \
              "\n:flavor: standoc\n\n== Scope"
      expect(asciidoc.extract_metanorma_options(input)).to eq(type: "standoc")
    end

    it "leaves paragraph-local attributes in the body" do
      header = "= Title\n:docnumber: 1\n"
      body = "First paragraph.\n\n:example: value\n\nSecond paragraph.\n"
      expect(asciidoc.header("#{header}\n#{body}")).to eq([header, body])
    end

    it "keeps a conditional author with the following class attribute" do
      header = "= T\nifndef::anon[]\nJo Doe <a@b.c>\nendif::[]\n" \
               ":mn-document-class: standoc\n"
      expect(asciidoc.header("#{header}\n== Scope")).to eq([header, "== Scope"])
    end

    it "ends before a body include even if a later block sets an attribute" do
      header = "= T\n:mn-document-class: standoc\n"
      body = "include::s1.adoc[]\n\n:foo: bar\n\ninclude::s2.adoc[]\n"
      expect(asciidoc.header("#{header}\n#{body}")).to eq([header, body])
    end

    ["Author Name", "v1.0, 2026-01-01", "Author Name\nv1.0, 2026-01-01"]
      .each do |details|
        it "finds the flavor after a blank line and #{details.inspect}" do
          input = "= Title\n\n#{details}\n\n:flavor: standoc\n\n== Scope"
          expect(asciidoc.extract_metanorma_options(input))
            .to eq(type: "standoc")
        end
      end

    it "keeps an adjacent attribute after a separated author line" do
      header = "= Title\n\nAuthor Name\n:mn-document-class: standoc\n"
      expect(asciidoc.header("#{header}\nBody.\n")).to eq([header, "Body.\n"])
    end

    it "finds the flavor after a revision separated from the author" do
      input = "= Title\nAuthor Name\n\nv1.0, 2026-01-01\n\n:flavor: standoc\n"
      expect(asciidoc.extract_metanorma_options(input)).to eq(type: "standoc")
    end

    it "keeps the first paragraph in the body when no attributes follow" do
      body = "First paragraph.\n\nSecond paragraph.\n"
      expect(asciidoc.header("= Title\n\n#{body}")).to eq(["= Title\n", body])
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
