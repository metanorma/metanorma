# frozen_string_literal: true

require_relative "../../spec_helper"

require "metanorma"

# The compile bridge hands the document's font declarations to the document
# HTML engine, which overrides the theme's font variables with them
# (metanorma-document#359).
RSpec.describe Metanorma::Core::Isodoc do
  let(:presentation_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="standoc" type="presentation">
        <bibdata type="standard">
          <title language="en" type="main">Fonts</title>
          <docidentifier type="standoc">STD 1</docidentifier>
          <language>en</language>
          <copyright><from>2026</from><owner><organization><name>Metanorma</name></organization></owner></copyright>
        </bibdata>
        <sections><clause id="s1" type="scope"><title>Scope</title><p id="p1">Text.</p></clause></sections>
      </metanorma>
    XML
  end

  it "carries the document's fonts to the document HTML engine" do
    converter = described_class.create(
      :standoc, lang: "en", script: "Latn", presxml: false,
                html_engine: :document,
                fonts: { body: "body-font", header: "header-font",
                         monospace: "monospace-font" },
    )
    html = converter.convert("test.presentation.xml", presentation_xml, true)

    aggregate_failures do
      expect(html).to include(%(--font-body: "body-font";))
      expect(html).to include(%(--font-sans: "header-font";))
      expect(html).to include(%(--font-mono: "monospace-font";))
    end
  end

  it "leaves the theme's fonts in place when the compile passes none" do
    converter = described_class.create(
      :standoc, lang: "en", script: "Latn", presxml: false,
                html_engine: :document,
    )
    html = converter.convert("test.presentation.xml", presentation_xml, true)

    expect(html).not_to include("body-font")
  end

  it "reads the document's font declarations off the header attributes" do
    node = Struct.new(:attrs) do
      def attr(name) = attrs[name]
    end.new({ "body-font" => "body-font", "header-font" => "header-font",
               "script" => "Latn" })

    converter = Metanorma::Standoc::Converter.new(:standoc, {})
    expect(converter.document_fonts(node)).to eq(
      body: "body-font", header: "header-font",
    )
  end

  it "declares no fonts for a node without them" do
    converter = Metanorma::Standoc::Converter.new(:standoc, {})
    expect(converter.document_fonts(nil)).to eq({})
  end

  it "still initialises the legacy converter when fonts are given" do
    converter = described_class.create(
      :standoc, lang: "en", script: "Latn", presxml: false,
                html_engine: :isodoc, fonts: { body: "body-font" },
    )

    expect(converter).to be_a(IsoDoc::HtmlConvert)
  end
end
