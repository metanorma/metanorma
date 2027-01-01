require "spec_helper"

RSpec.describe Metanorma::Presentation do # rubocop:disable RSpec/SpecFilePathFormat
  # The parser paths the fast paths replace, kept as the byte reference:
  # the exact bodies docid_l10n / stripsemx ran before they skipped the
  # parse for verbatim character data.
  def parsed_docid_l10n(text)
    text.sub!(%r{\p{Zs}\(all\p{Zs}parts\)}, "")
    x = Moxml.parse("<doc>#{text}</doc>").root
    (x.xpath(".//text()") - x.xpath(".//fn//text()")).each do |n|
      n.replace(n.text.gsub(/ /, "&#xa0;"))
    end
    x.children.to_xml(encoding: "UTF-8", indent: 0, expand_empty: false)
  end

  def parsed_stripsemx(elem)
    xml = Moxml::DocumentFragment.parse(elem)
    while (t = xml.at("//*[self::semx or (self::span and " \
                      "starts-with(@class, 'fmt-'))]"))
      t.replace(t.children)
    end
    xml.to_xml(encoding: "UTF-8", indent: 0, expand_empty: false)
  end

  def parsed_empty_xml?(str)
    return true if str.blank?

    Moxml::DocumentFragment.parse(str).to_str.strip.empty?
  end

  let(:convert) do
    klass = Metanorma::Presentation::XMLConvert.new(language: "en",
                                               script: "Latn")
    klass.i18n_init("en", "Latn", nil)
    klass
  end

  let(:xrefs) { new_xrefs }

  def text_inputs
    [
      "ISO 712", "ISO 712:2024", "ISO/IEC 123", "café", "e\u0301",
      "日本語", "😀", "ISO\u00a0712", "a > b", 'a "b" c', "a\tb",
      "a\nb", " leading ", "  ", "", "a\u2028b", "a\u0085b",
      "ISO &amp; 712", "ISO <em>712</em>", "a & b", "&#xa0;",
      "ISO 712 (all parts)", "a\rb", "]]>", "a\x01b", "\u{FFFE}"
    ]
  end

  def markup_inputs
    figure_span = "<span class='fmt-element-name'>Figure</span> 1"
    [
      "<semx element='autonum' source='x'>1</semx>",
      "<span class='fmt-caption-label'>Figure 1</span>",
      figure_span,
      "<semx element='autonum' source='x'>#{figure_span}</semx>",
    ]
  end

  def empty_inputs
    [
      "", "  ", "x", "\t\n", "  \u00a0", "Figure 1",
      "<p></p>", "<p> </p>",
      "<span class='fmt-caption-label'>Figure 1</span>",
      "&amp;", "&#xa0;", "<p>&#xa0;</p>", "a & b", "\r", "a\rb",
      "]]>", "\x01", "a\x01b", "\u{FFFE}"
    ]
  end

  def verbatim_verdicts
    { "ISO 712" => true, "ISO\u00a0712" => true,
      "ISO &amp; 712" => false, "x < y" => false,
      "a\rb" => false, "a\x01b" => false, "\u{FFFF}" => false }
  end

  it "classifies verbatim character data" do
    result = verbatim_verdicts.keys.to_h do |s|
      [s, convert.fragment_verbatim_text?(s)]
    end
    expect(result).to eq(verbatim_verdicts)
  end

  it "renders docid_l10n with the parse path's bytes" do
    expect(text_inputs.map { |i| [i, convert.docid_l10n(i.dup).b] })
      .to eq(text_inputs.map { |i| [i, parsed_docid_l10n(i.dup).b] })
  end

  it "renders docid_l10n spaces as non-breaking spaces" do
    expect(convert.docid_l10n("ISO 712")).to eq("ISO\u00a0712")
  end

  it "escapes a bare ampersand in a document identifier" do
    expect(convert.docid_l10n("John Wiley & Sons, Inc"))
      .to eq("John\u00a0Wiley\u00a0&amp;\u00a0Sons,\u00a0Inc")
    expect(convert.docid_l10n("A &amp; B")).to eq("A\u00a0&amp;\u00a0B")
  end

  it "keeps a less-than URL in a document identifier as text" do
    output = convert.docid_l10n(
      "WC3 Extensible Markup Language (XML) <https://www.w3.org/XML/1998/namespace",
    )
    expect(output).to eq(
      "WC3\u00a0Extensible\u00a0Markup\u00a0Language\u00a0(XML)\u00a0" \
      "&lt;https://www.w3.org/XML/1998/namespace",
    )
    expect { Moxml.parse("<doc>#{output}</doc>") }.not_to raise_error
  end

  it "keeps an escaped less-than and following spaces in a document identifier as text" do
    output = convert.docid_l10n("XML <  https")
    expect(output).to eq("XML\u00a0&lt;\u00a0\u00a0https")
    expect { Moxml.parse("<doc>#{output}</doc>") }.not_to raise_error

    # The decoded node text from an `&lt;` in the document identifier must
    # not be re-parsed as markup when its spaces become non-breaking.
    output = convert.docid_l10n(
      "WC3 Extensible Markup Language (XML) &lt;\u00a0\u00a0https://www.w3.org/XML/\u2026",
    )
    expect(output).to eq(
      "WC3\u00a0Extensible\u00a0Markup\u00a0Language\u00a0(XML)\u00a0" \
      "&lt;\u00a0\u00a0https://www.w3.org/XML/\u2026",
    )
    expect { Moxml.parse("<doc>#{output}</doc>") }.not_to raise_error
  end

  it "renders stripsemx with the parse path's bytes" do
    inputs = text_inputs + markup_inputs
    expect(inputs.map { |i| [i, xrefs.stripsemx(i).b] })
      .to eq(inputs.map { |i| [i, parsed_stripsemx(i).b] })
  end

  it "answers empty_xml? with the parse path's verdict" do
    expect(empty_inputs.map { |i| [i, convert.empty_xml?(i)] })
      .to eq(empty_inputs.map { |i| [i, parsed_empty_xml?(i)] })
  end
end
