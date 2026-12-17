require "spec_helper"

RSpec.describe IsoDoc::SourceHighlighter do
  it "falls back to plain text for unknown languages" do
    tokens = described_class.tokenize("hello <world>", "no-such-language")
    expect(described_class.render_tokens(tokens)).to eq("hello &lt;world&gt;")
  end

  it "preserves raw markup escapes outside highlighted spans" do
    source = "a\n{^^{<em>}^^}x{^^{</em>}^^}b"
    tokens = described_class.tokenize(source, "no-such-language")
    expect(described_class.render_tokens(tokens)).to eq("a\n<em>x</em>b")
  end

  it "formats line tables with gutter and code cells" do
    tokens = described_class.tokenize("one\ntwo\n", "no-such-language")
    table = described_class.format_line_table(tokens)
    expect(table).to include(%(<table class="rouge-line-table"><tbody>))
    expect(table).to include(%(<td class="rouge-gutter gl" style="-moz-user-select: none;-ms-user-select: none;-webkit-user-select: none;user-select: none;"><pre>1</pre></td>))
    expect(table).to include(%(<td class="rouge-code"><pre><code>one\n</code></pre></td></tr>))
    expect(table).to include(%(<tr id="line-2" class="lineno">))
  end

  it "coalesces adjacent tokens of the same class" do
    tokens = [
      described_class::RenderedToken.new(text: "<", role: "punctuation", modifiers: [], raw: false),
      described_class::RenderedToken.new(text: ">", role: "punctuation", modifiers: [], raw: false),
    ]
    expect(described_class.render_tokens(tokens)).to eq(%(<span class="p">&lt;&gt;</span>))
  end
end
