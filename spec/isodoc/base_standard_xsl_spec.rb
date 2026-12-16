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

  describe "untitled clauses" do
    let(:namespaces) do
      { "xsl" => "http://www.w3.org/1999/XSL/Transform",
        "fo" => "http://www.w3.org/1999/XSL/Format",
        "ns" => "https://www.metanorma.org/ns/standoc" }
    end
    let(:clause_match) { "ns:clause[@inline-header = 'true' and not(ns:title)]" }

    # Exercise the paragraph and caption templates without the full stylesheet's
    # Java extensions. The complete PDF is rendered separately with mn2pdf.
    let(:renderer) do
      sheet = Nokogiri::XML(<<~XML)
        <xsl:stylesheet version="1.0"
            xmlns:xsl="#{namespaces['xsl']}" xmlns:fo="#{namespaces['fo']}"
            xmlns:ns="#{namespaces['ns']}">
          <xsl:variable name="linebreak" select="'&#x2028;'"/>
          <xsl:template match="/">
            <fo:block><xsl:apply-templates/></fo:block>
          </xsl:template>
        </xsl:stylesheet>
      XML
      ["ns:p", "ns:fmt-xref-label", "#{clause_match}/ns:fmt-title"].each do |match|
        xsl.xpath("//xsl:template", namespaces)
          .select { |template| template["match"] == match && !template["mode"] }
          .each { |template| sheet.root.add_child(template.dup) }
      end
      Nokogiri::XSLT(sheet.to_xml)
    end

    def clause_xml(depth, attributes: 'inline-header="true"', prefix: "")
      number = Array.new(depth, "1").join(".")
      Nokogiri::XML(<<~XML)
        <clause xmlns="#{namespaces['ns']}" #{attributes}>
          #{prefix}
          <fmt-title depth="#{depth}">
            <span class="fmt-caption-label"><span class="autonum">#{number}</span><span class="fmt-caption-delim">.</span></span>
            <semx>Title mirror must not print</semx>
          </fmt-title>
          <fmt-xref-label>Clause #{number}</fmt-xref-label>
          <p id="first">Level #{depth} body.</p>
          <p id="second">Another paragraph.</p>
        </clause>
      XML
    end

    (1..5).each do |depth|
      it "renders the bare number and first paragraph inline at depth #{depth}" do
        result = renderer.transform(clause_xml(depth))
        inlines = result.xpath("/fo:block/fo:inline", namespaces)
        expect(inlines.map(&:text)).to eq(
          ["#{Array.new(depth, '1').join('.')}.", "Level #{depth} body."],
        )
        expect(inlines.first["font-weight"]).to eq("bold")
        expect(result.at_xpath("//fo:block[@id = 'second']", namespaces).text)
          .to eq("Another paragraph.")
        expect(result.text).not_to include("Title mirror", "Clause")
      end
    end

    it "does not make later paragraphs inline when another block precedes them" do
      input = clause_xml(2)
      input.at_xpath("//ns:p", namespaces).add_previous_sibling("<ul><li>List</li></ul>")
      result = renderer.transform(input)
      expect(result.at_xpath("//fo:block[@id = 'first']", namespaces)).not_to be_nil
    end

    it "leaves titled and explicitly non-inline clauses on their existing path" do
      inputs = [clause_xml(2, prefix: "<title>Heading</title>"),
                clause_xml(2, attributes: 'inline-header="false"'),
                clause_xml(2, attributes: "")]
      inputs.each do |input|
        result = renderer.transform(input)
        expect(result.at_xpath("//fo:inline[@font-weight = 'bold']", namespaces)).to be_nil
        expect(result.at_xpath("//fo:block[@id = 'first']", namespaces)).not_to be_nil
      end
    end

    it "omits untitled TOC entries and their caption text while visiting subclauses" do
      template = xsl.xpath("//xsl:template[@mode = 'contents']", namespaces)
        .find { |node| node["match"] == clause_match }
      expect(template).not_to be_nil
      expect(template.element_children.map(&:name)).to eq(["apply-templates"])
      traversal = template.element_children.first
      expect(traversal["mode"]).to eq("contents")
      expect(traversal["select"])
        .to eq("*[not(self::ns:fmt-title or self::ns:fmt-xref-label)]")
      expect(template.text.strip).to be_empty
    end
  end
end
