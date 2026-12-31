# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "zip"
require_relative "../../script/docx_content_check"

# Builds a minimal DOCX for the sample presentation XML, block by block, so
# each example can drop or move one block.
module DocxContentCheckBuilder
  OOXML = "http://schemas.openxmlformats.org"
  NS = "xmlns:w=\"#{OOXML}/wordprocessingml/2006/main\" " \
       "xmlns:m=\"#{OOXML}/officeDocument/2006/math\" " \
       "xmlns:wp=\"#{OOXML}/drawingml/2006/wordprocessingDrawing\"".freeze

  module_function

  def run(text)
    "<w:r><w:t xml:space=\"preserve\">#{text}</w:t></w:r>"
  end

  def para(text, style: nil, extra: "")
    ppr = style ? "<w:pPr><w:pStyle w:val=\"#{style}\"/></w:pPr>" : ""
    "<w:p>#{ppr}#{run(text)}#{extra}</w:p>"
  end

  def math(var)
    "<m:oMath><m:r><m:t>#{var}</m:t></m:r></m:oMath>"
  end

  def table(rows)
    trs = rows.map do |cells|
      tcs = cells.map { |c| "<w:tc><w:p>#{run(c)}</w:p></w:tc>" }
      "<w:tr>#{tcs.join}</w:tr>"
    end
    "<w:tbl>#{trs.join}</w:tbl>"
  end

  PICTURE = "<w:p><w:r><w:drawing><wp:inline/></w:drawing></w:r></w:p>"

  # Presentation XML edits for the cases the sample does not carry.
  SOURCECODE_BEFORE_P2 = {
    '<p id="scope-p2">' =>
      '<sourcecode id="src1"><body>puts 1</body>' \
      '<callout-annotation id="co1"><p id="co1-p">Prints one.</p>' \
      "</callout-annotation>" \
      '<fmt-sourcecode id="src1-fmt">puts 1</fmt-sourcecode></sourcecode>' \
      '<p id="scope-p2">',
  }.freeze
  # Math in the formula key's <dt>.
  FORMULA_KEY_MATH = {
    "<dt>x</dt>" =>
      "<dt><stem>x</stem><fmt-stem><math><mi>x</mi></math></fmt-stem></dt>",
  }.freeze
  # A figure key whose <dt> is math.
  FIGURE_KEY_MATH = {
    '<image id="img1"' =>
      "<key><dl><dt><fmt-stem><math><mi>y</mi></math></fmt-stem></dt>" \
      '<dd><p id="fig1-key">is the height</p></dd></dl></key><image id="img1"',
  }.freeze
  UNCAPTIONED_FIGURES = {
    "<fmt-name>Figure 1 — Diagram</fmt-name>" => "",
    '<formula id="frm1">' =>
      '<figure id="fig2"><image id="img2" src="data:image/png;base64,AA=="/>' \
      '</figure><formula id="frm1">',
  }.freeze

  # An icon inside the text of scope-p1.
  INLINE_IMAGE = {
    "names the subject." =>
      'names the <image id="icon1" src="x.png"/> subject.',
  }.freeze
  # A paragraph that is only an image, before scope-p2.
  IMAGE_ONLY_PARAGRAPH = {
    '<p id="scope-p2">' =>
      '<p id="icon-p"><image id="icon2" src="x.png"/></p><p id="scope-p2">',
  }.freeze

  # A second table, two rows like tab1 (or one), before scope-p2.
  def second_table(rows)
    trs = rows.map { |r| "<tr>#{r.map { |c| "<td>#{c}</td>" }.join}</tr>" }
    { '<p id="scope-p2">' =>
      "<table id=\"tab2\"><tbody>#{trs.join}</tbody></table>" \
      '<p id="scope-p2">' }
  end

  # As in OGC 19-004, normative references are stored last in <sections>
  # but displayed before the clause.
  SECTION_DISPLAY_ORDER = {
    '<clause id="scope">' => '<clause id="scope" displayorder="10">',
    %r{</sections>\s*<bibliography>} => "",
    '<references id="normrefs"' => '<references id="normrefs" displayorder="7"',
    "</bibliography>" => "</sections>",
  }.freeze

  # A references section whose entries are all hidden: not rendered.
  HIDDEN_REFERENCES = {
    "</bibliography>" =>
      '<references id="hidden-refs" hidden="true">' \
      '<fmt-title id="hidden-refs-title">Bibliography</fmt-title>' \
      '<bibitem id="hidden-b1" hidden="true">' \
      "<formattedref>Not rendered</formattedref></bibitem></references>" \
      "</bibliography>",
  }.freeze

  # A second captioned figure before scope-p2.
  SECOND_FIGURE = {
    '<p id="scope-p2">' =>
      '<figure id="fig0"><fmt-name>Figure 0 — Other</fmt-name>' \
      '<image id="img0" src="y.png"/></figure><p id="scope-p2">',
  }.freeze
  # An annex with an appendix after the bibliography.
  APPENDIX = {
    "</bibliography>" =>
      '</bibliography><annex id="a1"><fmt-title id="at">Annex A</fmt-title>' \
      '<appendix id="ap1"><fmt-title id="apt">Appendix 1 Extra</fmt-title>' \
      '<p id="ap">Appendix body here</p></appendix></annex>',
  }.freeze
  # A second captioned figure right before fig1.
  FIGURE_BEFORE_FIG1 = {
    '<figure id="fig1">' =>
      '<figure id="fig0"><fmt-name>Figure 0 — Other</fmt-name>' \
      '<image id="img0" src="y.png"/></figure><figure id="fig1">',
  }.freeze
  # An uncaptioned figure right before fig1.
  UNCAPTIONED_BEFORE_FIG1 = {
    '<figure id="fig1">' =>
      '<figure id="fig0"><image id="img0" src="y.png"/></figure>' \
      '<figure id="fig1">',
  }.freeze
  # An image-only paragraph right before fig1.
  IMAGE_PARAGRAPH_BEFORE_FIG1 = {
    '<figure id="fig1">' =>
      '<p id="icon-p"><image id="icon2" src="x.png"/></p><figure id="fig1">',
  }.freeze
  # A second footnote after the first.
  SECOND_FOOTNOTE = {
    "</fmt-footnote-container>" =>
      '<fmt-fn-body id="fnbody2" target="fn2" reference="2"><p>' \
      "Withdrawn on the first of May.</p></fmt-fn-body>" \
      "</fmt-footnote-container>",
  }.freeze
  # A term before scope-p2, laid out like rice.presentation.xml: its
  # semantic <source> (with a modification paragraph and math) is shadowed
  # by the rendered <fmt-termsource>.
  MODIFIED_TERM = {
    '<p id="scope-p2">' =>
      '<term id="term1"><preferred><expression><name>gel state</name>' \
      '</expression></preferred><fmt-preferred><p id="pref1">gel state</p>' \
      "</fmt-preferred><fmt-definition><p id=\"def1\">state of starch in " \
      'rice</p></fmt-definition><source status="modified">' \
      '<origin citeas="ISO 14864:1998"/><modification><p id="srcp1">Note 1 ' \
      "to entry added for <stem>n</stem><fmt-stem><math><mi>n</mi></math>" \
      "</fmt-stem>.</p></modification></source>" \
      '<fmt-termsource status="modified">[SOURCE: <semx element="source">' \
      '<origin citeas="ISO 14864:1998"/><semx element="origin">' \
      '<fmt-xref target="ISO14864">ISO 14864:1998, 3.1</fmt-xref></semx>, ' \
      'modified — <semx element="modification">Note 1 to entry added for ' \
      "<fmt-stem><math><mi>n</mi></math></fmt-stem>.</semx></semx>]" \
      '</fmt-termsource></term><p id="scope-p2">',
  }.freeze
  # A term before scope-p2 whose source is cited unchanged.
  IDENTICAL_TERM = {
    '<p id="scope-p2">' =>
      '<term id="term1"><fmt-preferred><p id="pref1">gel state</p>' \
      "</fmt-preferred><fmt-definition><p id=\"def1\">state of starch in " \
      'rice</p></fmt-definition><source status="identical">' \
      '<origin citeas="ISO 14864:1998"/></source>' \
      '<fmt-termsource id="fts1" status="identical">[SOURCE: ' \
      '<fmt-xref target="ISO14864">ISO 14864:1998, 3.1</fmt-xref>]' \
      '</fmt-termsource></term><p id="scope-p2">',
  }.freeze

  # Math in the scope heading.
  HEADING_MATH = {
    "1<tab/>Scope</fmt-title>" =>
      "1<tab/>Scope of <fmt-stem><math><mi>n</mi></math></fmt-stem>" \
      "</fmt-title>",
  }.freeze
  # Math in the first bibliography entry.
  BIBITEM_MATH = {
    "<em>Standard reference temperature</em>" =>
      "<em>Standard reference temperature</em> " \
      "<fmt-stem><math><mi>T</mi></math></fmt-stem>",
  }.freeze

  # The sample formula, with its key, as a whole.
  FORMULA = %r{<formula id="frm1">.*?</formula>}m

  # A formula whose math is the variable +var+.
  def formula_xml(id, var)
    "<formula id=\"#{id}\"><fmt-stem><math><mi>#{var}</mi></math>" \
      "</fmt-stem></formula>"
  end

  # Three formulas a, b, c in place of the sample formula.
  def three_formulas
    { FORMULA => formula_xml("f1", "a") + formula_xml("f2", "b") +
      formula_xml("f3", "c") }
  end

  # Formulas a and b, a paragraph between them, in place of the sample
  # formula.
  def formulas_around_paragraph
    { FORMULA => "#{formula_xml('f1', 'a')}<p id=\"mid\">Middle words here" \
                 "</p>#{formula_xml('f2', 'b')}" }
  end

  # Build options: +xml+ in place of the sample formula and its key.
  def in_place_of_formula(xml)
    { order: ORDER - [:frm1_key], blocks: { frm1: xml } }
  end

  def display_math(var)
    "<w:p><m:oMathPara>#{math(var)}</m:oMathPara></w:p>"
  end

  # Build options: formulas a and c only.
  def formulas_a_and_c
    in_place_of_formula(display_math("a") + display_math("c"))
  end

  # Build options: formula b, the paragraph, then formula a.
  def formulas_swapped
    in_place_of_formula(display_math("b") + para("Middle words here") +
                        display_math("a"))
  end

  # Build options: scope-p2 with other words and other math.
  def reworded_math_paragraph
    { blocks: { scope_p2: "<w:p>#{run('Completely different words ')}" \
                          "#{math('y')}</w:p>" } }
  end

  # scope-p2 with other words and other math.
  REWORDED_MATH_PARAGRAPH = {
    %r{<p id="scope-p2">.*?</p>}m =>
      '<p id="scope-p2">Alpha beta gamma <fmt-stem><math><mi>x</mi></math>' \
      "</fmt-stem></p>",
  }.freeze

  # A figure without a picture before scope-p2.
  PSEUDOCODE = {
    '<p id="scope-p2">' =>
      '<figure id="pc" class="pseudocode"><fmt-name>Figure 0</fmt-name>' \
      '<p id="pc1">step one</p><p id="pc2">step two</p></figure>' \
      '<p id="scope-p2">',
  }.freeze
  # A symbols list before scope-p2.
  SYMBOLS = {
    '<p id="scope-p2">' =>
      '<dl id="syms"><dt id="dt1">α</dt><dd><p id="d1">angle</p></dd>' \
      '<dt id="dt2">β</dt><dd><p id="d2">ratio</p></dd></dl>' \
      '<p id="scope-p2">',
  }.freeze
  # A paragraph that Word puts in the page header, before scope-p2.
  HEADER_PARAGRAPH = {
    '<p id="scope-p2">' =>
      '<p id="hdr-p">header text here</p><p id="scope-p2">',
  }.freeze
  # A figure key paragraph that is only an image.
  FIGURE_KEY_IMAGE = {
    '<image id="img1"' =>
      '<key><p id="fig1-key-img"><image id="img2" src="x.png"/></p></key>' \
      '<image id="img1"',
  }.freeze

  BLOCKS = {
    fwd_title: para("Foreword", style: "Heading1"),
    fwd_p1: para("This sample exercises the DOCX content check.",
                 extra: '<w:r><w:footnoteReference w:id="1"/></w:r>'),
    scope_title: para("1\tScope", style: "Heading1"),
    scope_p1: para("The scope paragraph names the subject."),
    scope_p2: "<w:p>#{run('Energy is ')}#{math('E=mc2')}#{run(' here.')}</w:p>",
    tab1: "#{para('Table 1 — Values', style: 'Caption')}" \
          "#{table([%w[Key Value], %w[A One]])}",
    fig1: "<w:p><w:r><w:drawing><wp:inline/></w:drawing></w:r></w:p>" \
          "#{para('Figure 1 — Diagram', style: 'Caption')}",
    frm1: "<w:p><m:oMathPara>#{math('x=1')}</m:oMathPara></w:p>",
    frm1_key: para("is the measured value"),
    inline_p: para("1.1 Inline header body."),
    refs_title: para("2\tNormative references", style: "Heading1"),
    refs_p: para("The following documents are referred to in the text."),
    iso1: para("ISO 1, Standard reference temperature"),
    iso2: para("ISO 2, Textile terms"),
  }.freeze

  ORDER = BLOCKS.keys.freeze

  STYLES = <<~XML.freeze
    <w:styles #{NS}>
      <w:style w:type="paragraph" w:styleId="Normal">
        <w:name w:val="Normal"/></w:style>
      <w:style w:type="paragraph" w:styleId="Heading1">
        <w:name w:val="heading 1"/><w:basedOn w:val="Normal"/>
        <w:pPr><w:outlineLvl w:val="0"/></w:pPr></w:style>
      <w:style w:type="paragraph" w:styleId="Caption">
        <w:name w:val="caption"/></w:style>
    </w:styles>
  XML

  # +with_note+: true for the sample footnote, a string for one footnote
  # with that text, false for none.
  def footnotes(with_note)
    text = with_note.is_a?(String) ? with_note : "Footnote text for the sample."
    note = '<w:footnote w:id="1"><w:p><w:r><w:footnoteRef/></w:r>' \
           "#{run(text)}</w:p></w:footnote>"
    "<w:footnotes #{NS}>" \
      '<w:footnote w:type="separator" w:id="-1">' \
      "<w:p><w:r><w:separator/></w:r></w:p></w:footnote>" \
      '<w:footnote w:type="continuationSeparator" w:id="0">' \
      "<w:p/></w:footnote>" \
      "#{note if with_note}</w:footnotes>"
  end

  def document(order, blocks)
    xml = order.map { |k| blocks.fetch(k) { BLOCKS.fetch(k) } }.join
    "<w:document #{NS}><w:body>#{xml}<w:sectPr/></w:body></w:document>"
  end

  def build(path, order: ORDER, blocks: {}, footnote: true, extra_parts: {})
    parts = { "[Content_Types].xml" => "<Types/>",
              "word/document.xml" => document(order, blocks),
              "word/styles.xml" => STYLES,
              "word/footnotes.xml" => footnotes(footnote) }.merge(extra_parts)
    Zip::File.open(path, create: true) do |zip|
      parts.each do |name, xml|
        zip.get_output_stream(name) do |f|
          f.write(xml)
        end
      end
    end
    path
  end

  # Per-type counts of the sample presentation XML.
  # Each rendered bibliography entry is a paragraph; the hidden one is not.
  SAMPLE_COUNTS = { "headings" => 3, "paragraphs" => 8, "tables" => 1,
                    "table_rows" => 2, "table_cells" => 4, "figures" => 1,
                    "images" => 1, "footnotes" => 1, "formulas" => 1,
                    "math" => 2 }.freeze

  # ORDER with +key+ put in front of +before+.
  def inserted(key, before:, order: ORDER)
    order.dup.insert(order.index(before), key)
  end

  # Build options: scope-p1 dropped, the sourcecode and its callout
  # rendered as paragraphs where the presentation XML has them (before
  # scope-p2).
  def sourcecode_without_p1
    { order: inserted(:src, before: :scope_p2, order: ORDER - [:scope_p1]),
      blocks: { src: para("puts 1") + para("Prints one.") } }
  end

  # Build options: fig1 and a second figure as adjacent picture paragraphs
  # with no caption between them.
  def adjacent_pictures
    { order: inserted(:fig2, before: :frm1),
      blocks: { fig1: PICTURE, fig2: PICTURE } }
  end

  # Build options: scope-p1 with a picture run inside its text.
  def inline_picture
    { blocks: { scope_p1: "<w:p>#{run('The scope paragraph names the ')}" \
                          "<w:r><w:drawing><wp:inline/></w:drawing></w:r>" \
                          "#{run(' subject.')}</w:p>" } }
  end

  # Build options: a picture-only paragraph before scope-p2.
  # A key paragraph led by the math of its <dt>.
  def key_para(var, text)
    "<w:p>#{math(var)}#{run(text)}</w:p>"
  end

  # Build options: the formula key paragraph carries its <dt> math.
  def formula_key_math
    { blocks: { frm1_key: key_para("x", "is the measured value") } }
  end

  # Build options: the figure key paragraph, with its <dt> math, after the
  # picture.
  def figure_key_math
    { order: inserted(:fig1_key, before: :frm1),
      blocks: { fig1_key: key_para("y", "is the height") } }
  end

  def picture_paragraph
    { order: inserted(:icon, before: :scope_p2), blocks: { icon: PICTURE } }
  end

  # Build options: +key+ before scope-p2, rendered as +xml+.
  def before_p2(key, xml)
    { order: inserted(key, before: :scope_p2), blocks: { key => xml } }
  end

  # Build options: tab2 before scope-p2, with tab1's table there and tab2's
  # table where tab1 is.
  def swapped_tables(rows)
    { order: inserted(:tab2, before: :scope_p2),
      blocks: { tab2: BLOCKS[:tab1], tab1: table(rows) } }
  end

  # Build options: tab2 dropped, an unrelated table first in the body.
  def cover_table_without_tab2
    { order: [:cover] + ORDER, blocks: { cover: table([%w[Cover Page]]) } }
  end

  # The term's paragraphs; its source paragraph, with its math, unless
  # +source+ is false.
  def term(source: true)
    xml = para("gel state") + para("state of starch in rice")
    return xml unless source

    xml + "<w:p>#{run('[SOURCE: ISO 14864:1998, 3.1, modified — Note 1 ' \
                      'to entry added for ')}#{math('n')}#{run('.]')}</w:p>"
  end

  # Build options: the scope heading with its math, or without it when
  # +math+ is false.
  def heading_math(math: true)
    xml = "<w:p><w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr>" \
          "#{run("1\tScope of ")}#{math('n') if math}</w:p>"
    { blocks: { scope_title: xml } }
  end

  # Build options: the first bibliography entry with its math, or without
  # it when +math+ is false.
  def bibitem_math(math: true)
    xml = "<w:p>#{run('ISO 1, Standard reference temperature ')}" \
          "#{math('T') if math}</w:p>"
    { blocks: { iso1: xml } }
  end

  # Build options: fig0 before scope-p2, with fig1 there and fig0 where
  # fig1 is.
  def swapped_figures
    { order: inserted(:fig0, before: :scope_p2),
      blocks: { fig0: BLOCKS[:fig1],
                fig1: PICTURE + para("Figure 0 — Other", style: "Caption") } }
  end

  # Build options: the annex heading and the appendix body, the appendix
  # heading dropped.
  def appendix_without_heading
    { order: ORDER + %i[annex appendix_p],
      blocks: { annex: para("Annex A", style: "Heading1"),
                appendix_p: para("Appendix body here") } }
  end

  # Build options: fig0 right before fig1, each figure's caption before its
  # picture.
  def captions_before_pictures
    { order: inserted(:fig0, before: :fig1),
      blocks: { fig0: para("Figure 0 — Other", style: "Caption") + PICTURE,
                fig1: para("Figure 1 — Diagram", style: "Caption") +
                  PICTURE } }
  end

  # The pseudocode figure: its paragraphs, then its caption.
  def pseudocode
    para("step one") + para("step two") + para("Figure 0", style: "Caption")
  end

  # fig1's picture, its key's picture paragraph, then its caption.
  def figure_with_key_picture
    PICTURE + PICTURE + para("Figure 1 — Diagram", style: "Caption")
  end

  # fig1's image with the SVG inlined into it, as isodoc's svg_extract
  # leaves it: the SVG has an image and text of its own. The sample DOCX
  # already has fig1 as one picture paragraph and its caption.
  INLINE_SVG_IMAGE = {
    %r{<image id="img1"[^>]*/>} =>
      '<image id="i1" mimetype="image/svg+xml">' \
      '<svg xmlns="http://www.w3.org/2000/svg">' \
      '<image href="data:image/png;base64,AA=="/><text>Label</text>' \
      "</svg></image>",
  }.freeze

  # The presentation stage moves a figure's footnote into its key.
  FIGURE_FOOTNOTE_KEY =
    "<key><dl><dt><p><fmt-fn-label><sup>a</sup></fmt-fn-label></p></dt>" \
    '<dd><fmt-fn-body id="figfn1"><semx><p id="figfn1-p">Footnote of the ' \
    "figure.</p></semx></fmt-fn-body></dd></dl></key>"

  # fig1 as two uncaptioned subfigures, with a footnote in its key when
  # +footnote+.
  def subfigures(footnote: false)
    { %r{<image id="img1"[^>]*/>} =>
      '<figure id="fig1a"><image id="img1" src="x.png"/></figure>' \
      '<figure id="fig1b"><image id="img2" src="y.png"/></figure>' \
      "#{FIGURE_FOOTNOTE_KEY if footnote}" }
  end

  # Build options: the two subfigure pictures, the caption, then the
  # footnote as a key paragraph when +footnote+.
  def subfigures_docx(footnote: false)
    xml = PICTURE + PICTURE + para("Figure 1 — Diagram", style: "Caption")
    xml += para("a\tFootnote of the figure.") if footnote
    { blocks: { fig1: xml } }
  end

  # Build options: the paragraph only in word/header1.xml.
  def header_paragraph
    { extra_parts: { "word/header1.xml" =>
                     "<w:hdr #{NS}>#{para('header text here')}</w:hdr>" } }
  end

  def references_first
    refs = %i[refs_title refs_p iso1 iso2]
    order = ORDER - refs
    order.insert(order.index(:scope_title), *refs)
  end

  # ORDER with the table and the figure after it swapped.
  def swapped
    order = ORDER.dup
    i = order.index(:tab1)
    order[i], order[i + 1] = order[i + 1], order[i]
    order
  end
end

RSpec.describe DocxContentCheck do
  let(:fixture) do
    File.expand_path("../fixtures/docx_content_check/sample.presentation.xml",
                     __dir__)
  end
  let(:dir) { Dir.mktmpdir }
  let(:builder) { DocxContentCheckBuilder }

  after { FileUtils.remove_entry(dir) }

  # Every type found as often as the sample has it, no ids missing.
  def complete
    builder::SAMPLE_COUNTS.to_h do |t, n|
      [t, a_hash_including("expected" => n, "found" => n, "missing_ids" => [])]
    end
  end

  def check(**opts)
    docx = builder.build(File.join(dir, "out.docx"), **opts)
    described_class.check(fixture, docx)
  end

  # Checks a DOCX against the sample with +edits+ (pattern => replacement)
  # applied to its XML.
  def check_edited(edits, **opts)
    described_class.check(edited(edits),
                          builder.build(File.join(dir, "out.docx"), **opts))
  end

  # The path of the sample with +edits+ applied.
  def edited(edits)
    xml = edits.reduce(File.read(fixture)) { |s, (from, to)| s.sub(from, to) }
    pres = File.join(dir, "edited.presentation.xml")
    File.write(pres, xml)
    pres
  end

  def without(key)
    builder::ORDER - [key]
  end

  # The report of a DOCX built with +opts+ includes these type entries.
  def report_types(**opts)
    check(**opts)["types"]
  end

  def lost(count, *ids)
    a_hash_including("missing" => count, "missing_ids" => ids)
  end

  def no_loss
    lost(0)
  end

  def moved(*ids)
    { "out_of_order" => ids.size, "out_of_order_ids" => ids }
  end

  it "reports zero loss when the DOCX carries every block" do
    expect(check).to include(
      "ok" => true, "types" => a_hash_including(complete),
      "order" => { "out_of_order" => 0, "out_of_order_ids" => [] }
    )
  end

  it "counts a paragraph whose text changed as present" do
    expect(report_types["paragraphs"]).to include("text_differs" => 1)
  end

  it "reports a dropped heading by id" do
    headings = a_hash_including("headings" => lost(1, "scope-title"))
    expect(check(order: without(:scope_title)))
      .to include("ok" => false, "types" => headings)
  end

  it "reports a dropped paragraph by id" do
    expect(report_types(order: without(:scope_p1)))
      .to include("paragraphs" => lost(1, "scope-p1"))
  end

  it "reports a dropped table with its rows and cells" do
    expect(report_types(order: without(:tab1))).to include(
      "tables" => lost(1, "tab1"), "table_rows" => lost(2, "tab1"),
      "table_cells" => lost(4, "tab1")
    )
  end

  it "reports a dropped table row against its table" do
    short = builder.table([%w[Key Value]])
    expect(report_types(blocks: { tab1: short })).to include(
      "tables" => no_loss, "table_rows" => lost(1, "tab1"),
      "table_cells" => lost(2, "tab1")
    )
  end

  it "reports a dropped figure with its image" do
    expect(report_types(order: without(:fig1)))
      .to include("figures" => lost(1, "fig1"), "images" => lost(1, "fig1"))
  end

  it "reports a dropped paragraph when sourcecode renders as a paragraph" do
    report = check_edited(builder::SOURCECODE_BEFORE_P2,
                          **builder.sourcecode_without_p1)
    paragraphs = a_hash_including("paragraphs" => lost(1, "scope-p1"))
    expect(report).to include("ok" => false, "types" => paragraphs)
  end

  # The neighbour keeps one word: equal math alone does not pair it.
  it "reports the dropped paragraph, not its changed neighbour" do
    changed = "<w:p>#{builder.run('Energy, completely different text ')}" \
              "#{builder.math('E=mc2')}</w:p>"
    expect(report_types(order: without(:scope_p1),
                        blocks: { scope_p2: changed }))
      .to include("paragraphs" => lost(1, "scope-p1"), "math" => no_loss)
  end

  it "counts adjacent uncaptioned figures one by one" do
    report = check_edited(builder::UNCAPTIONED_FIGURES,
                          **builder.adjacent_pictures)
    figures = a_hash_including("figures" => no_loss, "images" => no_loss)
    expect(report).to include("ok" => true, "types" => figures)
  end

  it "counts a paragraph with an inline image as a paragraph, not a figure" do
    report = check_edited(builder::INLINE_IMAGE, **builder.inline_picture)
    types = a_hash_including("paragraphs" => no_loss, "images" => no_loss,
                             "figures" => a_hash_including("found" => 1))
    expect(report).to include("ok" => true, "types" => types)
  end

  it "matches a paragraph that is only an image to its picture paragraph" do
    report = check_edited(builder::IMAGE_ONLY_PARAGRAPH,
                          **builder.picture_paragraph)
    types = a_hash_including("paragraphs" => no_loss, "images" => no_loss,
                             "figures" => no_loss)
    expect(report).to include("ok" => true, "types" => types)
  end

  # The sample's two math objects plus the one in a key, all found.
  def key_math_found
    a_hash_including("math" => a_hash_including("expected" => 3, "found" => 3,
                                                "missing_ids" => []))
  end

  it "does not charge math in a formula key to the formula" do
    report = check_edited(builder::FORMULA_KEY_MATH,
                          **builder.formula_key_math)
    expect(report).to include("ok" => true, "types" => key_math_found)
  end

  it "does not charge math in a figure key to the figure" do
    report = check_edited(builder::FIGURE_KEY_MATH,
                          **builder.figure_key_math)
    expect(report).to include("ok" => true, "types" => key_math_found)
  end

  it "reports a dropped paragraph of a formula key" do
    expect(report_types(order: without(:frm1_key)))
      .to include("paragraphs" => lost(1, "frm1-key"), "formulas" => no_loss)
  end

  it "reports dropped bibliography entries by id" do
    expect(check(order: builder::ORDER - %i[iso1 iso2])).to include(
      "ok" => false,
      "types" => a_hash_including("paragraphs" => lost(2, "ISO1", "ISO2")),
    )
  end

  it "accepts a references section in numeric display order" do
    report = check_edited(builder::SECTION_DISPLAY_ORDER,
                          order: builder.references_first)
    expect(report).to include("ok" => true, "order" => moved,
                              "types" => a_hash_including(complete))
  end

  it "reports references left in XML order against their display order" do
    report = check_edited(builder::SECTION_DISPLAY_ORDER)
    expect(report).to include(
      "ok" => false, "types" => a_hash_including(complete),
      "order" => moved("normrefs-title", "normrefs-p", "ISO1", "ISO2")
    )
  end

  it "reports a dropped footnote by id" do
    expect(report_types(footnote: false))
      .to include("footnotes" => lost(1, "fnbody1"))
  end

  it "reports a dropped formula with its math" do
    expect(report_types(order: without(:frm1)))
      .to include("formulas" => lost(1, "frm1"), "math" => lost(1, "frm1"))
  end

  it "reports inline math dropped from a paragraph against the paragraph" do
    plain = builder.para("Energy is E=mc2 here.")
    expect(report_types(blocks: { scope_p2: plain }))
      .to include("math" => lost(1, "scope-p2"))
  end

  it "reports a moved table or figure as out of order, not missing" do
    expect(check(order: builder.swapped)).to include(
      "ok" => false, "order" => moved(match(/\A(tab1|fig1)\z/)),
      "types" => a_hash_including("tables" => no_loss, "figures" => no_loss)
    )
  end

  # The table rows and cells of the sample plus tab2, all found.
  def tables_found(rows, cells)
    a_hash_including(
      "tables" => a_hash_including("expected" => 2, "found" => 2,
                                   "missing_ids" => []),
      "table_rows" => a_hash_including("expected" => rows, "found" => rows,
                                       "missing_ids" => []),
      "table_cells" => a_hash_including("expected" => cells, "found" => cells,
                                        "missing_ids" => []),
    )
  end

  # One swap reads as both tables moved, or as one table and the paragraph
  # between them moved: either way a table is among the moved ids.
  def a_table_moved
    a_hash_including("out_of_order_ids" => include(match(/\Atab[12]\z/)))
  end

  it "reports two swapped tables of one shape as out of order" do
    rows = [%w[C D], %w[E F]]
    report = check_edited(builder.second_table(rows),
                          **builder.swapped_tables(rows))
    expect(report).to include("ok" => false, "types" => tables_found(4, 8),
                              "order" => a_table_moved)
  end

  it "reports two swapped tables of different shapes as out of order" do
    rows = [%w[C D]]
    report = check_edited(builder.second_table(rows),
                          **builder.swapped_tables(rows))
    expect(report).to include("ok" => false, "types" => tables_found(3, 6),
                              "order" => a_table_moved)
  end

  # The table, its rows and its cells reported missing by +id+.
  def table_lost(id)
    a_hash_including(%w[tables table_rows table_cells].to_h do |t|
      [t, a_hash_including("missing_ids" => [id])]
    end)
  end

  it "reports a dropped table as missing beside an unrelated table" do
    report = check_edited(builder.second_table([%w[C D]]),
                          **builder.cover_table_without_tab2)
    expect(report).to include("ok" => false, "order" => moved,
                              "types" => table_lost("tab2"))
  end

  it "does not expect a hidden references section" do
    report = check_edited(builder::HIDDEN_REFERENCES)
    headings = a_hash_including("expected" => 3, "missing_ids" => [])
    types = a_hash_including("headings" => headings)
    expect(report).to include("ok" => true, "types" => types)
  end

  it "reports two swapped captioned figures as out of order" do
    report = check_edited(builder::SECOND_FIGURE, **builder.swapped_figures)
    figures = a_hash_including("figures" => no_loss, "images" => no_loss)
    expect(report).to include("ok" => false, "types" => figures,
                              "order" => moved("fig0", "fig1"))
  end

  it "reports a dropped appendix heading by id" do
    report = check_edited(builder::APPENDIX,
                          **builder.appendix_without_heading)
    headings = a_hash_including("expected" => 5, "missing_ids" => ["apt"])
    types = a_hash_including("headings" => headings)
    expect(report).to include("ok" => false, "types" => types)
  end

  it "keys figures whose captions come before their pictures" do
    report = check_edited(builder::FIGURE_BEFORE_FIG1,
                          **builder.captions_before_pictures)
    figures = a_hash_including("figures" => no_loss, "images" => no_loss)
    expect(report).to include("ok" => true, "types" => figures,
                              "order" => moved)
  end

  # Build options: a picture paragraph right before fig1's picture.
  def picture_before_fig1
    { order: builder.inserted(:fig0, before: :fig1),
      blocks: { fig0: builder::PICTURE } }
  end

  # Build options: fig0 right before fig1, fig0's picture dropped and its
  # caption kept, captions after their pictures.
  def picture_dropped_before_fig1
    { order: builder.inserted(:fig0, before: :fig1),
      blocks: { fig0: builder.para("Figure 0 — Other", style: "Caption") } }
  end

  it "reports the figure whose picture is dropped and caption kept" do
    report = check_edited(builder::FIGURE_BEFORE_FIG1,
                          **picture_dropped_before_fig1)
    expect(report["types"]).to include("figures" => lost(1, "fig0"),
                                       "images" => lost(1, "fig0"))
  end

  # Three figures fig0, fig1, fig2 in a row.
  def three_figures
    builder::FIGURE_BEFORE_FIG1.merge(
      '<formula id="frm1">' =>
        '<figure id="fig2"><fmt-name>Figure 2 — Third</fmt-name>' \
        '<image id="img2" src="z.png"/></figure><formula id="frm1">',
    )
  end

  # Build options: the three figures, fig1's picture dropped.
  def middle_picture_dropped
    order = builder.inserted(:fig0, before: :fig1)
    { order: builder.inserted(:fig2, before: :frm1, order: order),
      blocks: { fig0: captioned_picture("Figure 0 — Other"),
                fig1: builder.para("Figure 1 — Diagram", style: "Caption"),
                fig2: captioned_picture("Figure 2 — Third") } }
  end

  def captioned_picture(caption)
    builder::PICTURE + builder.para(caption, style: "Caption")
  end

  it "reports the middle figure whose picture is dropped and caption kept" do
    report = check_edited(three_figures, **middle_picture_dropped)
    expect(report["types"]).to include("figures" => lost(1, "fig1"),
                                       "images" => lost(1, "fig1"))
  end

  it "gives a caption after an uncaptioned figure to the captioned one" do
    report = check_edited(builder::UNCAPTIONED_BEFORE_FIG1,
                          **picture_before_fig1)
    expect(report).to include("ok" => true, "order" => moved)
  end

  it "gives a caption after a picture paragraph to the captioned figure" do
    report = check_edited(builder::IMAGE_PARAGRAPH_BEFORE_FIG1,
                          **picture_before_fig1)
    expect(report).to include("ok" => true, "order" => moved)
  end

  it "reports the dropped footnote, not the reworded one beside it" do
    report = check_edited(builder::SECOND_FOOTNOTE,
                          footnote: "Withdrawn on the 1st of May.")
    notes = lost(1, "fnbody1").and(a_hash_including("text_differs" => 1))
    expect(report["types"]).to include("footnotes" => notes)
  end

  it "reports the dropped middle formula of three by id" do
    report = check_edited(builder.three_formulas, **builder.formulas_a_and_c)
    types = a_hash_including("formulas" => lost(1, "f2"),
                             "math" => lost(1, "f2"))
    expect(report).to include("ok" => false, "types" => types)
  end

  it "reports a paragraph with other words and other math as missing" do
    report = check_edited(builder::REWORDED_MATH_PARAGRAPH,
                          **builder.reworded_math_paragraph)
    # The sample's one changed text is the inline-header paragraph.
    paragraphs = a_hash_including("missing_ids" => ["scope-p2"],
                                  "text_differs" => 1)
    expect(report["types"]).to include("paragraphs" => paragraphs)
  end

  it "counts a figure without a picture as its paragraphs" do
    report = check_edited(builder::PSEUDOCODE,
                          **builder.before_p2(:pc, builder.pseudocode))
    types = a_hash_including("figures" => no_loss, "paragraphs" => no_loss)
    expect(report).to include("ok" => true, "types" => types)
  end

  it "keys uncaptioned subfigures with the caption of their figure" do
    report = check_edited(builder.subfigures, **builder.subfigures_docx)
    figures = a_hash_including("figures" => no_loss, "images" => no_loss)
    expect(report).to include("ok" => true, "types" => figures,
                              "order" => moved)
  end

  it "counts a footnote in the key of a figure with subfigures as a " \
     "paragraph" do
    report = check_edited(builder.subfigures(footnote: true),
                          **builder.subfigures_docx(footnote: true))
    notes = no_loss.and(include("expected" => 1))
    types = a_hash_including("footnotes" => notes, "paragraphs" => no_loss)
    expect(report).to include("ok" => true, "types" => types)
  end

  it "counts an image with an inline SVG as one image, its text as none" do
    report = check_edited(builder::INLINE_SVG_IMAGE)
    types = a_hash_including("figures" => no_loss, "images" => no_loss,
                             "paragraphs" => a_hash_including("expected" => 8))
    expect(report).to include("ok" => true, "types" => types)
  end

  it "reports dropped terms of a definition list by id" do
    report = check_edited(builder::SYMBOLS,
                          **builder.before_p2(:syms, builder.para("angle") +
                                                     builder.para("ratio")))
    paragraphs = a_hash_including("paragraphs" => lost(2, "dt1", "dt2"))
    expect(report).to include("ok" => false, "types" => paragraphs)
  end

  it "counts the terms of a definition list as paragraphs" do
    xml = %w[α angle β ratio].map { |t| builder.para(t) }.join
    report = check_edited(builder::SYMBOLS, **builder.before_p2(:syms, xml))
    expect(report).to include("ok" => true)
  end

  # The term adds its preferred term, definition and source paragraph,
  # and the source's math once; the semantic <source> is not rendered.
  def term_counted_once
    a_hash_including(
      # The sample's one changed text is the inline-header paragraph.
      "paragraphs" => a_hash_including("expected" => 11, "missing_ids" => [],
                                       "text_differs" => 1),
      "math" => a_hash_including("expected" => 3, "missing_ids" => []),
    )
  end

  it "counts a term source once, as its rendered paragraph" do
    report = check_edited(builder::MODIFIED_TERM,
                          **builder.before_p2(:term1, builder.term))
    expect(report).to include("ok" => true, "types" => term_counted_once)
  end

  it "reports a dropped term source by id" do
    report = check_edited(builder::IDENTICAL_TERM,
                          **builder.before_p2(:term1,
                                              builder.term(source: false)))
    paragraphs = a_hash_including("paragraphs" => lost(1, "fts1"))
    expect(report).to include("ok" => false, "types" => paragraphs)
  end

  # The title's <tab/> separates the number from the words.
  it "matches a heading whose number Word supplies in place" do
    heading = builder.para("Scope", style: "Heading1")
    headings = a_hash_including("missing_ids" => [], "text_differs" => 1)
    expect(check(blocks: { scope_title: heading })).to include(
      "ok" => true, "types" => a_hash_including("headings" => headings),
    )
  end

  def math_found(count)
    a_hash_including("math" => a_hash_including("expected" => count,
                                                "found" => count,
                                                "missing_ids" => []))
  end

  it "counts math in a heading" do
    report = check_edited(builder::HEADING_MATH, **builder.heading_math)
    expect(report).to include("ok" => true, "types" => math_found(3))
  end

  it "reports math dropped from a heading against the heading" do
    report = check_edited(builder::HEADING_MATH,
                          **builder.heading_math(math: false))
    math = a_hash_including("math" => lost(1, "scope-title"))
    expect(report).to include("ok" => false, "types" => math)
  end

  it "reports math dropped from a bibliography entry against the entry" do
    report = check_edited(builder::BIBITEM_MATH,
                          **builder.bibitem_math(math: false))
    math = a_hash_including("math" => lost(1, "ISO1"))
    expect(report).to include("ok" => false, "types" => math)
  end

  it "counts math in a bibliography entry" do
    report = check_edited(builder::BIBITEM_MATH, **builder.bibitem_math)
    expect(report).to include("ok" => true, "types" => math_found(3))
  end

  it "counts a paragraph found only in a page header as found" do
    report = check_edited(builder::HEADER_PARAGRAPH, **builder.header_paragraph)
    paragraphs = a_hash_including("paragraphs" => no_loss)
    expect(report).to include("ok" => true, "types" => paragraphs)
  end

  it "counts an image-only paragraph of a figure key as a figure" do
    report = check_edited(builder::FIGURE_KEY_IMAGE,
                          blocks: { fig1: builder.figure_with_key_picture })
    types = a_hash_including("paragraphs" => no_loss, "images" => no_loss,
                             "figures" => no_loss)
    expect(report).to include("ok" => true, "types" => types)
  end

  it "reports a moved paragraph by id" do
    expect(check(order: without(:scope_p1) + [:scope_p1])).to include(
      "order" => moved("scope-p1"),
      "types" => a_hash_including("paragraphs" => no_loss),
    )
  end

  it "keeps document text out of the report" do
    json = JSON.generate(check(order: without(:scope_p1)))
    expect(json).not_to match(/scope paragraph|Footnote text|Foreword|Values/)
  end

  describe DocxContentCheck::CLI do
    let(:out) { StringIO.new }
    let(:err) { StringIO.new }

    def run_cli(*args)
      described_class.run(args, out: out, err: err)
    end

    it "prints JSON and a summary and exits 0 on zero loss",
       :aggregate_failures do
      expect(run_cli(fixture, builder.build(File.join(dir, "ok.docx")))).to eq 0
      expect(JSON.parse(out.string)).to include("ok" => true)
      expect(err.string).to start_with("docx-content-check OK: headings 3/3")
    end

    it "exits 1 when a type is short", :aggregate_failures do
      docx = builder.build(File.join(dir, "short.docx"), order: without(:frm1))
      expect(run_cli(fixture, docx)).to eq 1
      expect(err.string).to include("FAIL", "formulas 0/1 (-1) [1 ids]")
    end

    it "exits 1 when two formulas swap places", :aggregate_failures do
      docx = builder.build(File.join(dir, "sw.docx"),
                           **builder.formulas_swapped)
      expect(run_cli(edited(builder.formulas_around_paragraph), docx)).to eq 1
      expect(JSON.parse(out.string)["order"]["out_of_order"]).to be >= 1
    end

    it "writes the report to --json FILE", :aggregate_failures do
      path = File.join(dir, "report.json")
      run_cli("--json", path, fixture, builder.build(File.join(dir, "ok.docx")))
      expect(JSON.parse(File.read(path))).to include("docx" => "ok.docx")
      expect(out.string).to be_empty
    end

    it "exits 2 on a presentation XML without a root element",
       :aggregate_failures do
      empty = File.join(dir, "empty.presentation.xml")
      File.write(empty, "")
      expect(run_cli(empty, builder.build(File.join(dir, "ok.docx")))).to eq 2
      expect(err.string).to start_with("docx-content-check: ")
    end

    it "exits 2 on a usage error", :aggregate_failures do
      expect(run_cli(fixture)).to eq 2
      expect(err.string).to include("Usage")
    end
  end
end
