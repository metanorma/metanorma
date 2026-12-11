# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A note can carry more than paragraphs: formulas and source code (in the
# note grammar), and examples, figures or tables (outside it, but present in real
# presentation XML, e.g. a figure "Source" note holding a literal block).
# The model read only some of them and the renderer drew fewer still, so
# their text vanished from the page while the old HTML kept it.
RSpec.describe "HTML renderer note block children" do
  def note_id = "_ad906fa0-7033-c28a-5e70-b7e81432743f"

  def extra_blocks
    <<~XML
      <sourcecode id="note-code"><body>puts "note code"</body></sourcecode>
      <example id="note-example"><p id="note-example-p">note example</p></example>
      <figure id="note-figure"><pre id="note-pre">see the source listing</pre></figure>
      <table id="note-table"><tbody><tr><td>note cell</td></tr></tbody></table>
    XML
  end

  def note
    @note ||= begin
      fixture = File.expand_path(
        "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
      )
      xml = File.read(fixture).sub(
        %r{(<note id="#{note_id}".*?)(</note>)}m, "\\1#{extra_blocks}\\2"
      )
      html = Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      )
      Nokogiri::HTML(html).at_css("##{note_id}")
    end
  end

  it "keeps the note's paragraph" do
    expect(note.text).to include("Lower mass fractions of moisture")
  end

  it "keeps source code inside the note" do
    expect(note.at_css("#note-code").text).to include('puts "note code"')
  end

  it "keeps an example inside the note" do
    expect(note.at_css("#note-example").text).to include("note example")
  end

  it "keeps a figure with a literal block inside the note" do
    expect(note.at_css("#note-figure pre").text)
      .to eq("see the source listing")
  end

  it "keeps a table inside the note" do
    expect(note.at_css("#note-table td").text.strip).to eq("note cell")
  end
end
