# frozen_string_literal: true

require "spec_helper"

# STS export: section titles carrying a formula with its presentation
# mirror, annex subclauses (AnnexSection has no @type), and
# cross-references inside superscript and monospace runs.
RSpec.describe "STS export of titles, annex subclauses and nested xrefs" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  def profile(reader_class)
    Metanorma::Document::Sts::Profile.new(name: :export_crashes_spec,
                                          reader_class: reader_class)
  end

  def convert(body, reader_class: Metanorma::Iso::Document::Root)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard">
          <title language="en" type="main">Export</title>
          <language>en</language>
        </bibdata>
        #{body}
      </metanorma>
    XML
    registered = profile(reader_class)
    Metanorma::Document::Sts::Profiles.register(registered)
    Metanorma::Document::Sts.convert(xml, profile: registered)
  ensure
    Metanorma::Document::Sts::Profiles.delete(:export_crashes_spec)
  end

  def clause(content)
    <<~XML
      <sections>
        <clause id="_c1"><title>Values</title>
          #{content}
        </clause>
      </sections>
    XML
  end

  def fmt_stem(source)
    <<~XML.strip
      <fmt-stem type="MathML"><semx element="stem" source="#{source}"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>D</mi></math><asciimath>D</asciimath></semx></fmt-stem>
    XML
  end

  def stem(id)
    <<~XML.strip
      <stem type="MathML" block="false" id="#{id}"><math xmlns="http://www.w3.org/1998/Math/MathML"><mi>D</mi></math><asciimath>D</asciimath></stem>
    XML
  end

  def xref
    '<fmt-xref target="_c1">Clause 1</fmt-xref>'
  end

  it "writes the formula of a title with its mirror once" do
    out = convert(<<~XML)
      <sections>
        <clause id="_c1"><title>Limit #{stem('_s1')}#{fmt_stem('_s1')} value</title></clause>
      </sections>
    XML

    expect(out).to include("<title>Limit  D  value</title>")
  end

  it "keeps the formula of a title carrying only the mirror" do
    out = convert(<<~XML)
      <sections>
        <clause id="_c1"><title>Limit #{fmt_stem('_s1')} value</title></clause>
      </sections>
    XML

    expect(out).to include("<title>Limit  D  value</title>")
  end

  it "exports an annex subclause" do
    skip "metanorma-ogc is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-ogc")
    out = convert(<<~XML, reader_class: Metanorma::Ogc::Document::Root)
      <annex id="_a1"><title>Annex A</title>
        <clause id="_a2"><title>Conformance</title><p>Body text.</p></clause>
      </annex>
    XML

    expect(out).to include("<title>Conformance</title>", "Body text.")
  end

  it "keeps a cross-reference inside a superscript" do
    out = convert(clause("<p>See<sup>#{xref}</sup>.</p>"))

    expect(out).to match(%r{<sup><xref [^>]*rid="_c1">Clause 1</xref></sup>})
  end

  it "keeps a presented cross-reference inside monospace text" do
    mirror = %(<semx element="xref" source="_x1">#{xref}</semx>)
    out = convert(clause(%(<p><tt><xref target="_c1" id="_x1"/>#{mirror}</tt></p>)))

    expect(out).to match(%r{<monospace>\s*<xref [^>]*rid="_c1">Clause 1</xref>\s*</monospace>})
  end
end
