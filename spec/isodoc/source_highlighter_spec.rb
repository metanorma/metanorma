require "spec_helper"

RSpec.describe IsoDoc::SourceHighlighter do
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
    doc = Nokogiri::XML(<<~XML)
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <sourcecode lang="ruby" id="s"><fmt-sourcecode lang="ruby">puts x</fmt-sourcecode></sourcecode>
      </iso-standard>
    XML
    convert = IsoDoc::XslfoPdfConvert.new({ sourcehighlighter: true, source_theme: "metanorma" })
    convert.project_sourcecode_for_pdf(doc)
    fmt = doc.at("//*[local-name() = 'fmt-sourcecode']")
    expect(fmt.to_xml).to include(%(role="entity.name.builtin"))
    expect(fmt.to_xml).to include(%(foreground="#C34E00"))
    expect(fmt.to_xml).not_to include("class=")
    expect(fmt.to_xml).not_to include("sl-")
  end
end
