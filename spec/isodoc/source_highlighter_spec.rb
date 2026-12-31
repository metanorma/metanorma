require "spec_helper"

RSpec.describe Metanorma::Presentation::SourceHighlighter do
  it "falls back to plain text for unknown languages" do
    tokens = described_class.tokenize("hello <world>", "no-such-language")
    html = described_class.render_html(tokens)
    expect(html).to include("hello &lt;world&gt;")
    expect(html).to include(%(<span class="sl-text">))
  end

  it "preserves raw markup escapes outside highlighted spans" do
    source = "a\n{^^{<em>}^^}x{^^{</em>}^^}b"
    tokens = described_class.tokenize(source, "no-such-language")
    expect(described_class.render_html(tokens)).to eq(
      %(<span class="sl-text">a\n</span><em><span class="sl-text">x</span></em><span class="sl-text">b</span>),
    )
  end

  it "formats line tables with gutter and code cells" do
    tokens = described_class.tokenize("one\ntwo\n", "no-such-language")
    table = described_class.line_table_html(tokens)
    expect(table).to include(%(<table class="sourcecode-line-table"><tbody>))
    expect(table).to include(%(<td class="sourcecode-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;"><pre>1</pre></td>))
    expect(table).to include(%(<td class="sourcecode-code"><pre><code>))
    expect(table).to include(%(<tr id="line-2" class="lineno">))
  end

  it "renders word run properties from resolved styles" do
    token = described_class::RenderedToken.new(
      text: "x", role: "keyword", modifiers: [], raw: false,
      style: { "foreground" => "#0000FF", "bold" => true, "italic" => true,
               "underline" => true },
    )
    expect(described_class.render_word([token])).to eq(
      %(<span style="color:#0000FF;font-weight:bold;font-style:italic;text-decoration:underline">x</span>),
    )
  end

  it "projects FO-ready spans for PDF backends" do
    tokens = described_class.tokenize("x", "no-such-language")
    expect(described_class.render_pdf_projection(tokens)).to include(%(role="text"))
  end

  it "projects resolved theme styles into the PDF sourcecode XML" do
    doc = moxml_tree(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sourcecode lang="ruby" id="s"><fmt-sourcecode lang="ruby">puts x</fmt-sourcecode></sourcecode>
      </iso-standard>
    XML
    convert = Metanorma::Output::XslfoConvert.new({ sourcehighlighter: true, source_theme: "metanorma" })
    convert.project_sourcecode_for_pdf(doc)
    fmt = doc.at("//*[local-name() = 'fmt-sourcecode']")
    expect(fmt.to_xml).to include(%(role="entity.name.builtin"))
    expect(fmt.to_xml).to include(%(foreground="#C34E00"))
    expect(fmt.to_xml).not_to include("class=")
    expect(fmt.to_xml).not_to include("sl-")
  end

  it "mints unique line row ids across line-numbered sourcecode blocks" do
    doc = moxml_tree(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sourcecode lang="ruby" id="s1" linenums="true"><fmt-sourcecode lang="ruby">puts 1</fmt-sourcecode></sourcecode>
        <sourcecode lang="ruby" linenums="true"><fmt-sourcecode id="f2" lang="ruby">puts 2</fmt-sourcecode></sourcecode>
      </iso-standard>
    XML
    convert = Metanorma::Output::XslfoConvert.new({ sourcehighlighter: true, source_theme: "metanorma" })
    convert.project_sourcecode_for_pdf(doc)
    ids = doc.xpath("//*[local-name() = 'tr'][@id]").map { |tr| tr["id"] }
    expect(ids).to eq(%w[s1_line-1 f2_line-1])
  end

  it "restores callout markers into PDF line-numbered sourcecode rows" do
    doc = moxml_tree(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sourcecode lang="ruby" id="s" linenums="true"><fmt-sourcecode lang="ruby">puts 1 <callout target="c1">1</callout>
puts 2</fmt-sourcecode></sourcecode>
      </iso-standard>
    XML
    convert = Metanorma::Output::XslfoConvert.new(
      { sourcehighlighter: true, source_theme: "metanorma" },
    )
    convert.project_sourcecode_for_pdf(doc)
    rows = doc.xpath("//*[local-name() = 'tr'][@id]")
    expect(rows.map { |tr| tr["id"] }).to eq(%w[s_line-1 s_line-2])
    callout = rows.first.at(".//*[local-name() = 'callout']")
    expect(callout["target"]).to eq("c1")
    expect(callout.parent["role"]).to eq("comment")
    expect(callout.parent["foreground"]).to eq("#FF0000")
    expect(rows[1].at(".//*[local-name() = 'callout']")).to be_nil
  end

  it "restores callout markers into non-line-numbered PDF sourcecode" do
    doc = moxml_tree(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sourcecode lang="ruby" id="s"><fmt-sourcecode lang="ruby">puts 1 <callout target="c1">1</callout></fmt-sourcecode></sourcecode>
      </iso-standard>
    XML
    convert = Metanorma::Output::XslfoConvert.new(
      { sourcehighlighter: true, source_theme: "metanorma" },
    )
    convert.project_sourcecode_for_pdf(doc)
    callout = doc.at("//*[local-name() = 'callout']")
    expect(callout["target"]).to eq("c1")
    expect(callout.parent["role"]).to eq("comment")
    expect(callout.parent["foreground"]).to eq("#FF0000")
  end
end
