# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/document/builder"

RSpec.describe "Metanorma::Document::Builder::SvgImages" do
  let(:fixtures) { File.expand_path("../../../fixtures", __dir__) }
  let(:attribute_svg) { File.join(fixtures, "invalid_svg_attribute.svg") }
  let(:text_svg) { File.join(fixtures, "invalid_svg_text.svg") }
  let(:aria_label_svg) { File.join(fixtures, "invalid_svg_aria_label.svg") }
  let(:viewbox_svg) { File.join(fixtures, "invalid_svg_viewbox_nonascii.svg") }
  let(:malformed_svg) { File.join(fixtures, "malformed_svg_unclosed.svg") }
  let(:valid_svg) { File.expand_path("../../../assets/test.svg", __dir__) }

  def inline_content(path)
    Metanorma::Document::Builder::SvgImages.inline_content(path, Dir.pwd)
  end

  def build_xml(path)
    Metanorma::Document::Builder.parse("= Example\n\nimage::#{path}[]\n").to_xml
  end

  it "repairs an illegal XML control character in an attribute before embedding" do
    content = inline_content(attribute_svg)
    expect(content).not_to include("\u0001")
    expect(content).to include('class="shapebody"')
    expect { Moxml.parse(content) }.not_to raise_error
  end

  it "repairs an illegal XML control character in text before embedding" do
    content = inline_content(text_svg)
    expect(content).not_to include("\u0001")
    expect(content).to include(">AB<")
    expect { Moxml.parse(content) }.not_to raise_error
  end

  it "repairs the U+0001 aria-label pattern without raising through Moxml" do
    content = inline_content(aria_label_svg)
    expect(content).not_to include("\u0001")
    expect(content).to include("Common")
    expect { Moxml.parse(content) }.not_to raise_error
  end

  it "embeds a repaired SVG when building the document model" do
    xml = build_xml(attribute_svg)
    expect(xml).to include("shapebody")
    expect(xml).not_to include("\u0001")
    expect { Moxml.parse(xml) }.not_to raise_error
  end

  it "embeds a viewBox-repaired SVG whose repair output carries non-ASCII text" do
    content = inline_content(viewbox_svg)
    expect(content).not_to be_nil
    expect(content).to include("Café")
    expect(content).to include('viewBox="0 0 120 40"')
    expect(content.encoding).to eq(Encoding::UTF_8)
    expect { Moxml.parse(content) }.not_to raise_error
  end

  it "embeds the viewBox-repaired non-ASCII SVG when building the document model" do
    xml = build_xml(viewbox_svg)
    expect(xml).to include("Café")
    expect(xml).to include('viewBox="0 0 120 40"')
    expect { Moxml.parse(xml) }.not_to raise_error
  end

  it "leaves a valid SVG embedded as authored" do
    content = inline_content(valid_svg)
    expect(content).to include("<svg")
    expect { Moxml.parse(content) }.not_to raise_error
  end

  it "does not embed an unrepairable malformed SVG and does not crash the build" do
    expect(inline_content(malformed_svg)).to be_nil
    xml = build_xml(malformed_svg)
    expect(xml).not_to include("<svg")
  end
end
