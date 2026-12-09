# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

# A formatted term-note label carries its own delimiter ("NOTE –"); the
# template must not add a colon, and must escape the label.
RSpec.describe "HTML renderer term note label" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }

  def note_html(inner)
    note = Metanorma::Standoc::Document::Terms::TermNote
      .from_xml("<termnote id=\"n\">#{inner}<p>Body</p></termnote>")
    renderer.render_term_note(note)
  end

  def label(html)
    html[%r{<span class="term-note-label">(.*?)</span>}m, 1]
  end

  it "keeps an en-dash delimiter without adding a colon" do
    expect(label(note_html("<fmt-name>NOTE –</fmt-name>"))).to eq("NOTE – ")
  end

  it "keeps a colon-terminated label as it is" do
    expect(label(note_html("<fmt-name>Note 1 to entry:</fmt-name>")))
      .to eq("Note 1 to entry: ")
  end

  it "keeps a full-width delimiter" do
    expect(label(note_html("<fmt-name>注記１：</fmt-name>"))).to eq("注記１： ")
  end

  it "uses the default colon for a semantic note without a formatted name" do
    expect(label(note_html(""))).to eq("Note to entry: ")
  end

  it "escapes the label" do
    html = note_html("<fmt-name>&lt;b&gt;X&lt;/b&gt; &amp; Y</fmt-name>")
    expect(label(html)).to eq("&lt;b&gt;X&lt;/b&gt; &amp; Y ")
  end
end
