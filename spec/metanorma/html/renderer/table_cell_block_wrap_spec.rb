# frozen_string_literal: true

require "spec_helper"
require "metanorma/html/generator"
require "metanorma/html/base_renderer"

# A table cell whose presentation content is already block HTML (a
# paragraph followed by a NOTE block, or several paragraphs) must not be
# wrapped in another <p>: the nested paragraph is not valid HTML.
RSpec.describe "HTML renderer table cell block wrapping" do
  let(:renderer) { Metanorma::Html::Renderers::BlockRenderer.new(nil) }

  def wrap(html)
    renderer.send(:wrap_table_cell_content, html)
  end

  it "does not wrap a paragraph followed by a note block" do
    html = "<p id='_p'>A hint.</p>\n" \
           "<div class='note-block'><p>NOTE</p></div>\n"
    expect(wrap(html)).to eq(html.strip)
  end

  it "does not wrap several paragraphs" do
    html = "<p>One.</p><p>Two.</p>"
    expect(wrap(html)).to eq(html)
  end

  it "does not wrap a list or a table" do
    expect(wrap("<ul><li>A</li></ul>")).to eq("<ul><li>A</li></ul>")
    expect(wrap("<table><tr><td>A</td></tr></table>"))
      .to eq("<table><tr><td>A</td></tr></table>")
  end

  it "keeps a single paragraph as it is" do
    expect(wrap("<p id='_p'>Text.</p>")).to eq("<p id='_p'>Text.</p>")
  end

  it "wraps a bare inline run in a paragraph" do
    expect(wrap("Text.")).to eq("<p>Text.</p>")
  end
end
