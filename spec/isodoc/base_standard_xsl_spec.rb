# frozen_string_literal: true

require "spec_helper"

# base.standard.xsl renders the semantic layer of the presentation XML
# (metanorma-standoc#1446). The fmt-era markup around it splits in two:
# constructs whose content is rendered elsewhere (caches, mirrors of
# rendered semantic elements) must be suppressed — left to XSLT's built-in
# rules they double-render and land blocks at invalid tree positions —
# while constructs that are the sole carrier of rendered content must keep
# falling through. This spec pins that split on the stylesheet itself; the
# render-level proof is the mn-samples-standoc PDF recorded in the PR.
RSpec.describe "base.standard.xsl fmt-era constructs" do
  subject(:xsl) { Nokogiri::XML(File.read(File.join(__dir__, "..", "..", "lib", "isodoc", "base.standard.xsl"))) }

  def template_matches
    xsl.xpath("//xsl:template", "xsl" => "http://www.w3.org/1999/XSL/Transform")
       .map { |t| t["match"] }.compact
  end

  def empty_template_for?(element)
    xsl.xpath("//xsl:template[@match = '#{element}']",
              "xsl" => "http://www.w3.org/1999/XSL/Transform")
       .any? { |t| t.elements.empty? && t.text.strip.empty? }
  end

  it "suppresses the cross-reference label cache, not the cross-references" do
    expect(empty_template_for?("ns:fmt-xref-label")).to be(true)
    expect(template_matches).not_to include("ns:fmt-xref")
  end

  it "suppresses the collected footnote bodies, rendered from the semantic fn" do
    expect(empty_template_for?("ns:fmt-fn-body | ns:fmt-footnote-container")).to be(true)
  end

  it "suppresses the identifier mirror, rendered from its semantic sibling" do
    expect(empty_template_for?("ns:fmt-identifier")).to be(true)
  end

  it "suppresses table, dl, figure, and example fmt-name in default mode and renders them in presentation mode" do
    %w[table dl figure example].each do |container|
      default_suppressed = xsl.xpath(
        "//xsl:template[not(@mode) and contains(@match, 'ns:#{container}/ns:fmt-name')]",
        "xsl" => "http://www.w3.org/1999/XSL/Transform",
      ).any? { |t| t.elements.empty? && t.text.strip.empty? }
      presentation_handled = xsl.xpath(
        "//xsl:template[@mode = 'presentation' and contains(@match, 'ns:#{container}/ns:fmt-name')]",
        "xsl" => "http://www.w3.org/1999/XSL/Transform",
      ).any?

      expect(default_suppressed).to be(true), "expected empty default template for ns:#{container}/ns:fmt-name"
      expect(presentation_handled).to be(true), "expected presentation template for ns:#{container}/ns:fmt-name"
    end
  end

  it "keeps caption-label and obligation from fmt-title when a semantic title is present" do
    tmpl = xsl.at_xpath(
      "//xsl:template[@match = 'ns:fmt-title[../ns:title]']",
      "xsl" => "http://www.w3.org/1999/XSL/Transform",
    )
    expect(tmpl).not_to be_nil
    expect(tmpl.to_xml).to include("fmt-caption-label")
    expect(tmpl.to_xml).to include("fmt-obligation")
  end

  # The mirrors below are the sole carrier of rendered content: the term
  # mirrors hold the resolved concept cross-references ("paddy (Clause
  # 3.1)"), fmt-xref holds the cross-reference text beside an empty
  # semantic xref, fmt-stem is the only layer that reaches the MathML
  # (suppressing it blanked every formula on the smoke document), semx
  # wraps real content. A wholesale mirror suppress blanked every
  # cross-reference and every formula.
  it "does not suppress the content-carrying mirrors wholesale" do
    expect(template_matches).not_to include(
      "ns:*[starts-with(local-name(), 'fmt-')]", "ns:semx",
      "ns:fmt-definition", "ns:fmt-preferred", "ns:fmt-admitted", "ns:fmt-deprecates",
      "ns:fmt-concept", "ns:fmt-termsource", "ns:fmt-stem",
    )
  end
end
