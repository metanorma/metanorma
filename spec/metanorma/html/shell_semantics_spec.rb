# frozen_string_literal: true

require "spec_helper"
require "metanorma/html"

# One main landmark, the document title as the page's only h1, and the
# top-level sections (preface, clauses, index) descending from h2.
RSpec.describe "HTML renderer document shell semantics" do
  def render_html
    root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title><language>en</language></bibdata>
        <preface><clause type="toc" id="toc"><title>Contents</title></clause></preface>
        <sections>
          <clause id="c1"><title>Scope</title>
            <clause id="c1-1"><title>Sub</title><p>Text</p></clause>
          </clause>
        </sections>
        <indexsect id="idx"><title>Index</title></indexsect>
      </metanorma>
    XML
    Metanorma::Html::StandardRenderer.new.generate_full_document(root)
  end

  def main_content(html)
    html[%r{<main class="doc-content"[^>]*>(.*?)</main>}m, 1]
  end

  def heading_levels(html)
    main_content(html).scan(%r{<h([1-6])\b}).flatten.map(&:to_i)
  end

  it "renders a single main landmark" do
    expect(render_html.scan(/<main\b/).length).to eq(1)
  end

  it "renders the document title as the page's only h1" do
    html = render_html

    aggregate_failures do
      expect(html).to include(%(<h1 class="doc-title">))
      expect(html).to include(%(<span class="title-text">Doc</span>))
      expect(html.scan(/<h1\b/).length).to eq(1)
    end
  end

  it "starts the top-level sections at h2 with no skipped levels" do
    levels = heading_levels(render_html)

    aggregate_failures do
      expect(levels).to eq([1, 2, 2, 3, 2])
      expect(levels.each_cons(2).none? { |a, b| b > a + 1 }).to be(true)
    end
  end

  it "places the document title before the top-level sections" do
    html = render_html
    title_at = html.index(%(<h1 class="doc-title">))
    contents_at = html.index(%(>Contents</h))

    expect(title_at).to be < contents_at
  end
end
