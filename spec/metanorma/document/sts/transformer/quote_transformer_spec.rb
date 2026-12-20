# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::QuoteTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :quote_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:attribution) { "<attribution><p>Example author</p><p>Example source</p></attribution>" }
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Quotes</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title>
            <quote id="quote1">
              <p>First quoted paragraph.</p>
              <p>Second quoted paragraph.</p>
              #{attribution}
            </quote>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }
  let(:schema) do
    path = File.join(Gem.loaded_specs.fetch("sts").full_gem_path,
                     "reference-docs/NISO-STS-extended-1-2-MathML3-XSD",
                     "NISO-STS-extended-1-mathml3.xsd")
    Moxml.new(:nokogiri).xsd_file(path)
  end

  it "emits attrib after the quote paragraphs, preserving the ID and attribution text" do
    expect(sts_xml).to match(%r{<disp-quote id="quote1">\s*<p>First quoted paragraph\.</p>\s*<p>Second quoted paragraph\.</p>\s*<attrib>Example author Example source</attrib>\s*</disp-quote>})
    expect(sts_xml).not_to include("<attribution>")
  end

  it "validates the attributed quote against the NISO STS 1.2 XSD" do
    expect(schema.validate(sts_xml)).to be_empty
  end

  context "without attribution" do
    let(:attribution) { "" }

    it "keeps both quote paragraphs without adding an attrib" do
      expect(sts_xml).to match(%r{<disp-quote id="quote1">\s*<p>First quoted paragraph\.</p>\s*<p>Second quoted paragraph\.</p>\s*</disp-quote>})
      expect(schema.validate(sts_xml)).to be_empty
    end
  end

  context "with a blank attribution" do
    let(:attribution) { "<attribution><p> </p></attribution>" }

    it "omits the empty attrib and remains schema valid" do
      expect(sts_xml).not_to include("<attrib", "<attribution")
      expect(schema.validate(sts_xml)).to be_empty
    end
  end
end
