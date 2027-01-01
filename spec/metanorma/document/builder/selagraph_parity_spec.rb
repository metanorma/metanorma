# frozen_string_literal: true

require "tmpdir"

RSpec.describe "Selagraph and AsciiDoc semantic XML parity" do
  def normalized(xml)
    xml.gsub(/_[0-9a-f-]{36}/, "_ID")
  end

  it "produces identical semantic XML for a paired section and inline markup" do
    Dir.mktmpdir("selagraph-parity") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=scope]
        == Scope

        This document specifies *rice* footnote:[A footnote.] and let stem:[t_90] be the time.

        * one
        * two

        |===
        | A | B
        |===
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        This document specifies *rice*{ type: footnote | A footnote. } and let { type: math.formula, surface: asciimath | t_90 } be the time.

        * one
        * two

        |===
        | A | B
        |===
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end

  it "produces identical semantic XML for paired terms and bibliography" do
    Dir.mktmpdir("selagraph-parity-terms") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=terms]
        == Terms and definitions

        paddy::
        rice retaining its husk after threshing

        [type=normref]
        == Normative references

        * [[[iso712,ISO 712:2009]]], Cereals and cereal products — Determination of moisture content
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Terms and definitions
        type: iso-standard.section.terms

        {
        type: glossarist.concept
        designations { type: glossarist.expression-designation, text: paddy, language: eng, normativeStatus: preferred }
        definition { content: rice retaining its husk after threshing }
        }

        ~~ Normative references
        type: iso-standard.section.normref

        {
        type: relaton.bibliographic-item
        id: iso712
        identifier { type: pubid.iso, docnumber: 712, year: 2009 }
        title: Cereals and cereal products — Determination of moisture content
        }
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end
  it "produces identical semantic XML for paired table headers, spans and column styles" do
    Dir.mktmpdir("selagraph-parity-table") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=scope]
        == Scope

        [cols="<,^",options="header"]
        |===
        | A | B
        2+| Span | C
        |===
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        [cols="<,^",options="header"]
        |===
        | A | B
        2+| Span | C
        |===
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end

  it "produces identical semantic XML for paired source blocks with callouts" do
    Dir.mktmpdir("selagraph-parity-callout") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=scope]
        == Scope

        [source,ruby]
        ----
        puts "Hi" <1>
        ----
        <1> Print a greeting.
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        [source,ruby]
        ----
        puts "Hi" <1>
        ----
        <1> Print a greeting.
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end

  it "produces identical semantic XML for paired cross references and footnotes" do
    Dir.mktmpdir("selagraph-parity-xref") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=scope]
        == Scope

        See <<scope>> and <<scope,the scope>> footnote:[A footnote.].
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        See <<scope>> and <<scope,the scope>>{ type: footnote | A footnote. }.
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end

  it "produces identical semantic XML for paired role spans" do
    Dir.mktmpdir("selagraph-parity-span") do |dir|
      adoc = File.join(dir, "doc.adoc")
      sel = File.join(dir, "doc.sel")
      File.write(adoc, <<~ADOC)
        = Rice
        :docnumber: 17301
        :language: en
        :mn-document-class: generic

        [type=scope]
        == Scope

        A [.underline]#span# here.
      ADOC
      File.write(sel, <<~SEL)
        meta {
          mn-document-class: generic
          docnumber: 17301
          language: en
        }

        = Rice

        ~~ Scope
        type: iso-standard.section.scope

        A [underline]#span# here.
      SEL
      from_adoc = Metanorma::Document::Builder.parse(
        File.read(adoc), format: :asciidoc, base_dir: dir
      ).to_xml
      from_sel = Metanorma::Document::Builder.parse(
        File.read(sel), format: :selagraph, base_dir: dir
      ).to_xml
      expect(normalized(from_sel)).to eq(normalized(from_adoc))
    end
  end

end
