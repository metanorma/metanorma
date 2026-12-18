# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"

# A document that declares its fonts (the header attributes the compile
# passes through) gets them in the stylesheet's font variables, whatever
# the theme's stacks are (metanorma-document#359).
RSpec.describe "document font attributes" do
  let(:xml) do
    File.read(File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                               __dir__))
  end
  let(:doc) { Metanorma::Iso::Document::Root.from_xml(xml) }

  def font_variables(html)
    names = { "body" => "font-body", "sans" => "font-sans", "mono" => "font-mono" }
    names.to_h do |key, var|
      value = html[/--#{var}:\s*([^;]+);/, 1]
      [key, value&.strip]
    end
  end

  it "overrides the theme's font variables with the document's fonts" do
    html = Metanorma::Iso::Html::Renderer.new.generate_full_document(
      doc, fonts: { body: "body-font", header: "header-font",
                    monospace: "monospace-font" }
    )
    vars = font_variables(html)

    aggregate_failures do
      expect(vars["body"]).to eq(%("body-font"))
      expect(vars["sans"]).to eq(%("header-font"))
      expect(vars["mono"]).to eq(%("monospace-font"))
    end
  end

  it "passes a declared font stack through as written" do
    html = Metanorma::Iso::Html::Renderer.new.generate_full_document(
      doc, fonts: { body: '("Serif A", serif)' }
    )
    expect(font_variables(html)["body"]).to eq('("Serif A", serif)')
  end

  it "keeps the theme's fonts when the document declares none" do
    html = Metanorma::Iso::Html::Renderer.new.generate_full_document(doc)
    themed = Metanorma::Iso::Html::Renderer.new.generate_full_document(
      doc, fonts: { body: "body-font" }
    )

    expect(font_variables(html)["body"]).not_to eq(font_variables(themed)["body"])
  end

  describe "font_url stylesheet link" do
    it "emits the font stylesheet and preconnect hints when the theme has a URL" do
      html = Metanorma::Iso::Html::Renderer.new.generate_full_document(doc)

      expect(html).to include("https://fonts.googleapis.com")
      expect(html).to include("https://fonts.gstatic.com")
      expect(html).to match(%r{<link href="[^"]+" rel="stylesheet" />})
    end

    it "omits the empty stylesheet link when the theme font_url is blank" do
      theme = Metanorma::Html::Theme.new(font_url: "")
      html = Metanorma::Iso::Html::Renderer.new.generate_full_document(
        doc, theme: theme
      )

      expect(html).not_to include('href=""')
      expect(html).not_to include("fonts.googleapis.com")
      expect(html).not_to include("fonts.gstatic.com")
    end
  end
end
