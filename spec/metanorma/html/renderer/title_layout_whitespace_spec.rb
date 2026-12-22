# frozen_string_literal: true

require "nokogiri"
require "spec_helper"

# A pretty-printed presentation XML pads the generated fmt-* segments
# with newline whitespace text nodes. That is layout noise, not content:
# emitted verbatim it turns the numbered heading "2.7" into "2 . 7"
# (#1820). A single-line space between segments is authored content and
# stays.
RSpec.describe "presentation layout whitespace in titles" do
  let(:fixture) do
    File.expand_path("../../../fixtures/label_parity/invented.presentation.xml",
                     __dir__)
  end
  let(:source) { File.read(fixture) }

  def parse(xml)
    Metanorma::Mirror::Output::Pipeline::Steps::ParseXml.new
      .flavor_class("standoc").from_xml(xml)
  end

  def page(xml)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(parse(xml)))
  end

  def heading_texts(doc)
    doc.css("h1, h2, h3, h4, h5, h6").map do |h|
      h.text.tr("\u00a0", " ").squeeze(" ").strip
    end
  end

  def toc_texts(doc)
    doc.css("a.toc-link").map { |a| a.text.tr("\u00a0", " ").squeeze(" ").strip }
  end

  let(:flat_subclause_title) do
    '<fmt-title id="ft3"><span class="fmt-caption-label">' \
      '<semx element="autonum" source="_general">2</semx>' \
      '<span class="fmt-autonum-delim">.</span>' \
      '<semx element="autonum" source="sub">7</semx></span>' \
      '<span class="fmt-caption-delim"><tab/></span>' \
      '<semx element="title" source="t3">Detail</semx></fmt-title>'
  end

  let(:spaced_subclause_title) do
    <<~XML.strip
      <fmt-title id="ft3">
        <span class="fmt-caption-label">
          <semx element="autonum" source="_general">2</semx>
          <span class="fmt-autonum-delim">.</span>
          <semx element="autonum" source="sub">7</semx>
        </span>
        <span class="fmt-caption-delim"><tab/></span>
        <semx element="title" source="t3">Detail</semx>
      </fmt-title>
    XML
  end

  it "prints the number components of a pretty-printed title glued" do
    xml = source.sub(flat_subclause_title, spaced_subclause_title)
    expect(xml).not_to eq(source)

    doc = page(xml)
    expect(heading_texts(doc)).to include("2.7 Detail")
    expect(toc_texts(doc)).to include("2.7 Detail")
  end

  it "keeps a single-line space between title segments" do
    doc = page(source)
    expect(toc_texts(doc)).to include("Table 5—Sizes", "Figure 4—Shapes")
  end
end
