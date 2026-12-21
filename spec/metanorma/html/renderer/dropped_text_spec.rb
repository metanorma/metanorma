# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/standard_renderer"

# Text that sat in the presentation XML but never reached the page,
# because the model had no place for its element.
RSpec.describe "HTML renderer text that used to be dropped" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  let(:fixture) do
    File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
  end

  def page(xml)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(
                     Metanorma::Iso::Document::Root.from_xml(xml),
                   ))
  end

  def with_clause_content(content)
    File.read(fixture).sub(%r{(<clause id="[^"]*"[^>]*>)}, "\\1#{content}")
  end

  it "keeps a caption set as fmt-name inside a table header paragraph" do
    table = '<table id="req"><thead><tr><th><p class="RecommendationTitle">' \
            '<fmt-name><span class="fmt-caption-label">Requirements class ' \
            "<semx element=\"autonum\">1</semx></span></fmt-name></p>" \
            "</th></tr></thead><tbody><tr><td>body</td></tr></tbody></table>"

    expect(page(with_clause_content(table)).at_css("th").text.strip)
      .to eq("Requirements class 1")
  end

  it "keeps both language strings of a formatted reference" do
    entry = '<bibitem id="two-languages"><formattedref>' \
            '<em><string language="zh">大米测定</string></em> ' \
            '<em><string language="en">Rice determination</string></em>' \
            "</formattedref>" \
            '<docidentifier type="ordinal">[9]</docidentifier></bibitem>'
    xml = File.read(fixture)
      .sub(%r{(<bibliography>.*?)(<bibitem)}m, "\\1#{entry}\\2")

    expect(page(xml).text).to include("大米测定", "Rice determination")
  end

  it "keeps quoted entries in a references section, after their lead-in" do
    model = Metanorma::Standoc::Document::Sections::StandardReferencesSection
    skip "needs a metanorma that reads them" unless model.attributes.key?(:quote)

    content = "<p>Change the following reference:</p>" \
              "<quote><p>IEEE Std 802.21, amended.</p></quote>" \
              "<p>Insert the following:</p>"
    xml = File.read(fixture)
      .sub(%r{(<references[^>]*normative="true"[^>]*>.*?)(</references>)}m,
           "\\1#{content}\\2")

    expect(page(xml).text.gsub(/\s+/, " ")).to include(
      "Change the following reference: IEEE Std 802.21, amended. " \
      "Insert the following:",
    )
  end

  # ISO/IEC Directives name their annexes SA, SB and so on.
  it "keeps the letters an annex declares for itself" do
    xml = File.read(fixture).sub(/(<annex\b[^>]*?) autonum="A"/, '\\1 autonum="SH"')

    expect(page(xml).css("h1").map(&:text).grep(/Annex/).first)
      .to include("Annex SH")
  end

  it "keeps the number an appendix declares for itself" do
    appendix = '<appendix id="app-a" autonum="7"><title>Criteria</title>' \
               "<p>text</p></appendix>"
    xml = File.read(fixture).sub(%r{(<annex id="AnnexA".*?)(</annex>)}m,
                                 "\\1#{appendix}\\2")
    model = Metanorma::Iso::Document::Root.from_xml(xml)
    labeller = Metanorma::Html::Labeller.new(
      Metanorma::Html::LabelProfile.path_for("iso"), labels: {}, root: model
    )
    declared = model.annex.flat_map { |a| Array(a.appendix) }.first

    expect(labeller.label_for(declared).value).to eq("A.7")
  end

  # A subclause already carries the whole number ("A.1"), not a segment.
  it "does not repeat the annex letter in an annex subclause" do
    clause = '<clause id="sub-a" autonum="A.1"><title>Sampling</title>' \
             "<p>text</p></clause>"
    xml = File.read(fixture).sub(%r{(<annex id="AnnexA".*?)(</annex>)}m,
                                 "\\1#{clause}\\2")
    model = Metanorma::Iso::Document::Root.from_xml(xml)
    labeller = Metanorma::Html::Labeller.new(
      Metanorma::Html::LabelProfile.path_for("iso"), labels: {}, root: model
    )

    expect(labeller.label_for_id("sub-a").value).not_to include("A.A")
  end

  %w[sub sup].each do |tag|
    it "keeps math set inside <#{tag}>, after its leading text" do
      math = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>k</mi></math>'
      inline = "<p id=\"math-#{tag}\">L<#{tag}>e,<stem id=\"s-#{tag}\" type=\"MathML\">#{math}</stem>" \
               "<fmt-stem type=\"MathML\"><semx element=\"stem\" source=\"s-#{tag}\">#{math}</semx>" \
               "</fmt-stem></#{tag}></p>"

      shown = page(with_clause_content(inline)).at_css("p#math-#{tag} #{tag}")

      expect(shown.text.gsub(/\s+/, "")).to eq("e,k")
    end
  end

  # The index isodoc writes has its terms straight in the list item.
  it "keeps math and emphasis written directly in a list item" do
    math = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>F</mi></math>'
    item = "<ul><li id=\"direct-item\"><stem id=\"s-li\" type=\"MathML\">#{math}</stem>" \
           "<fmt-stem type=\"MathML\"><semx element=\"stem\" source=\"s-li\">#{math}" \
           "</semx></fmt-stem>-test, <em>ratio</em></li></ul>"

    shown = page(with_clause_content(item)).at_css("li#direct-item")
    shown.css(".li-label").remove

    expect(shown.text.gsub(/\s+/, "")).to eq("F-test,ratio")
  end

  # Cross-references in an item come as a source element plus its rendering.
  it "shows a presented cross-reference in a list item once" do
    item = "<ul><li id=\"xref-item\">see <xref target=\"AnnexA\" id=\"x1\"/>" \
           "<semx element=\"xref\" source=\"x1\"><fmt-xref target=\"AnnexA\">" \
           "Annex Z</fmt-xref></semx></li></ul>"

    shown = page(with_clause_content(item)).at_css("li#xref-item")
    shown.css(".li-label").remove

    expect(shown.text.gsub(/\s+/, "")).to eq("seeAnnexZ")
  end

  it "renders a floating title at its depth, with inline markup" do
    model = Metanorma::Standoc::Document::Sections::FloatingTitle
    title = model.from_xml('<floating-title id="f1" depth="3">Annex ' \
                           "<em>files</em></floating-title>")

    # A metanorma that does not read the title's content must not crash.
    html = Metanorma::Html::StandardRenderer.new.render_floating_title(title)

    expect(html).to include("<h3")
    if model.attributes.key?(:text)
      expect(html).to include("Annex <em>files</em>")
    end
  end

  # Presentation XML holds a floating title twice: the source element and the
  # paragraph isodoc sets it as.
  it "shows a presented floating title once, as a heading at its depth" do
    pair = '<floating-title depth="4" semx-id="ft" original-id="ft">Native ' \
           '<em>Statistics</em></floating-title><p id="ft" depth="4" ' \
           'type="floating-title"><semx element="floating-title" source="ft">' \
           "Native <em>Statistics</em></semx></p>" \
           '<p id="amended" type="floating-title">Amended clause</p>'

    shown = page(with_clause_content(pair))

    expect(shown.text.scan(/Native\s+Statistics/).size).to eq(1)
    expect(shown.at_css("h4#ft em").text).to eq("Statistics")
    expect(shown.css("h4").map { |h| h.text.strip }).not_to include("")
    expect(shown.at_css("p#amended").text).to eq("Amended clause")
  end

  it "keeps a formula in a term example, between its paragraphs" do
    math = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>T</mi></math>'
    example = "<termexample id=\"tex-1\"><p>The period is</p>" \
              "<formula id=\"tex-f\"><stem type=\"MathML\">#{math}</stem></formula>" \
              "<p>where it applies.</p></termexample>"
    xml = File.read(fixture).sub(%r{(<term [^>]*>.*?)(</term>)}m,
                                 "\\1#{example}\\2")

    shown = page(xml).at_css("#tex-1").text.gsub(/\s+/, " ")

    expect(shown).to match(/The period is ?.*T.*where it applies\./)
  end

  def stem(id, symbol)
    math = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mi>#{symbol}</mi></math>"
    "<stem id=\"#{id}\" type=\"MathML\">#{math}</stem><fmt-stem type=\"MathML\">" \
      "<semx element=\"stem\" source=\"#{id}\">#{math}</semx></fmt-stem>"
  end

  it "keeps both formulas of a two-symbol key term" do
    list = "<dl id=\"two-symbols\"><dt>#{stem('s1', 'P')}, #{stem('s2', 'Q')}</dt>" \
           "<dd><p>pressures</p></dd></dl>"

    shown = page(with_clause_content(list)).at_css("dl#two-symbols dt")

    expect(shown.text.gsub(/\s+/, "")).to eq("P,Q")
  end

  it "keeps a formula inside a footnote, after its lead-in" do
    note = "<p>Model<fn reference=\"9\" id=\"fn9\"><p>Here</p>" \
           "<formula id=\"fn-formula\">#{stem('s3', 'W')}</formula></fn></p>"

    shown = page(with_clause_content(note)).css("body").text.gsub(/\s+/, " ")

    expect(shown).to match(/Here ?W/)
  end

  it "takes the display title in the document's own language" do
    xml = File.read(fixture)
      .sub(%r{<language current="true">en</language>},
           '<language current="true">fr</language>')
    model = Metanorma::Iso::Document::Root.from_xml(xml)
    renderer = Metanorma::Html::StandardRenderer.new
    renderer.document = model

    expect(renderer.extract_display_title(model.bibdata))
      .to start_with("Céréales et légumineuses")
  end
end
