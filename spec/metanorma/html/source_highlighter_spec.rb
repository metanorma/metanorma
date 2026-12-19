# frozen_string_literal: true

require "moxml"
require "spec_helper"

RSpec.describe Metanorma::Html::SourceHighlighter do
  # Spans off, entities back to characters: the emitted html must
  # decode to exactly the input text.
  def decoded(html)
    html.gsub(%r{</?span[^>]*>}, "")
      .gsub("&lt;", "<").gsub("&gt;", ">").gsub("&amp;", "&")
  end

  it "wraps tag names, attribute names and values in theme classes" do
    html = described_class.highlight(
      %(<SeaIce gml:id="ID1">), lang: "xml"
    )
    expect(html).to include(%(<span class="sl-entity-name-tag">&lt;SeaIce</span>))
    expect(html).to include(%(<span class="sl-entity-name-attribute">gml:id=</span>))
    expect(html).to include(%(<span class="sl-string">"ID1"</span>))
    expect(decoded(html)).to eq(%(<SeaIce gml:id="ID1">))
  end

  it "escapes content outside tags" do
    html = described_class.highlight(
      "<snowDepth>10</snowDepth>", lang: "xml"
    )
    expect(html).to include(%(<span class="sl-entity-name-tag">&lt;snowDepth</span>))
    expect(html).not_to include("<snowDepth")
    expect(decoded(html)).to eq("<snowDepth>10</snowDepth>")
  end

  it "keeps self-closing and closing markers" do
    html = described_class.highlight("</gml:exterior>", lang: "xml")
    expect(html).to include("&lt;/gml:exterior&gt;")
    expect(decoded(html)).to eq("</gml:exterior>")

    html = described_class.highlight("<br/>", lang: "xml")
    expect(decoded(html)).to eq("<br/>")
  end

  it "highlights comments as a whole" do
    html = described_class.highlight("a<!-- note -->b", lang: "xml")
    expect(html).to include(
      %(<span class="sl-comment">&lt;!-- note --&gt;</span>),
    )
    expect(decoded(html)).to eq("a<!-- note -->b")
  end

  it "highlights other languages Semalume knows" do
    html = described_class.highlight(%(puts "hi"), lang: "ruby")
    expect(decoded(html)).to eq(%(puts "hi"))
    expect(html).to include(%(<span class="sl-entity-name-builtin">puts</span>))
  end

  it "tolerates unterminated tags" do
    html = described_class.highlight("<SeaIce", lang: "xml")
    expect(decoded(html)).to eq("<SeaIce")
  end

  it "does not treat > inside attribute values as a tag end" do
    source = %(<a title="x > y" href="#">t</a>)
    html = described_class.highlight(source, lang: "xml")
    expect(decoded(html)).to eq(source)
    doc = Moxml.new.parse_html("<pre>#{html}</pre>")
    tag_texts = doc.root.xpath(".//span").select do |span|
      span["class"].to_s.split.include?("sl-entity-name-tag")
    end.map(&:text)
    expect(tag_texts).to eq(["<a", ">", "</a>"])
  end

  it "escapes ampersands in text and values" do
    html = described_class.highlight("<t a='&'>x & y</t>", lang: "xml")
    expect(html).to include("&amp;")
    expect(decoded(html)).to eq("<t a='&'>x & y</t>")
  end

  it "passes through unknown languages escaped and unhighlighted" do
    html = described_class.highlight("<tag>", lang: "notalanguage")
    expect(html).to eq("&lt;tag&gt;")
  end

  it "tolerates nil text" do
    expect(described_class.highlight(nil, lang: "xml")).to eq("")
  end

  it "ships a default dark theme with the document palette" do
    expect(File.file?(described_class::THEME_FILE)).to be true

    css = described_class.css(scope: "figure.sourcecode pre")
    expect(css).to include("figure.sourcecode pre .sl-entity-name-tag{color:#7ee787}")
    expect(css).to include("figure.sourcecode pre .sl-entity-name-attribute{color:#79c0ff}")
    expect(css).to include("figure.sourcecode pre .sl-string{color:#a5d6ff}")
    expect(css).to include("figure.sourcecode pre .sl-comment{color:#8b949e;font-style:italic}")
  end
end
