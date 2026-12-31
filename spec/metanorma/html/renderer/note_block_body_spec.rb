# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/document"
require "metanorma/html"

# A note may hold a block and no paragraph, such as the UN "Source" line
# under a figure.
RSpec.describe "HTML note without a paragraph" do
  def note(body)
    model = Metanorma::Document::Components::Blocks::NoteBlock.from_xml(
      "<note id='n1'><fmt-name><span class='fmt-caption-label'>Source</span>" \
      "</fmt-name><fmt-xref-label>Figure 1, Note</fmt-xref-label>#{body}</note>",
    )
    Nokogiri::HTML.fragment(
      Metanorma::Html::StandardRenderer.new.render_note(model),
    )
  end

  it "prints a figure in the note once, after the label" do
    html = note("<figure id='f1'><pre id='p1'>pond</pre></figure>")
    expect(html.css("#f1").size).to eq(1)
    expect(html.at_css(".note-block").text.split(/[[:space:]]+/)
      .reject(&:empty?)).to eq(%w[Source pond])
  end

  it "prints loose text once, without the cross-reference label" do
    html = note("two &lt; three<ul id='u1'><li id='l1'><p id='p2'>ponds</p></li></ul>")
    expect(html.at_css(".note-block").text.split(/[[:space:]]+/).reject(&:empty?))
      .to eq(%w[Source two < three ponds])
  end
end
