# frozen_string_literal: true

require "spec_helper"
require "support/flavor_registration"

RSpec.describe "HTML renderer quote attribution" do
  let(:renderer) { SpecFlavors::IsoRenderer.new }

  def quote_html(inner)
    quote = Metanorma::Document::Components::MultiParagraph::QuoteBlock
      .from_xml("<quote><p>Quoted</p>#{inner}</quote>")
    renderer.render_quote(quote)
  end

  it "escapes markup in the author" do
    html = quote_html("<author>&lt;img src=x onerror=alert(1)&gt; &amp; Co</author>")
    expect(html).to include("&lt;img src=x onerror=alert(1)&gt; &amp; Co")
    expect(html).not_to include("<img")
  end

  it "shows an ordinary author and source" do
    html = quote_html("<author>A. Writer</author><source>Some Book</source>")
    expect(html).to include("— A. Writer, Some Book")
  end

  it "keeps formatting in an explicit attribution" do
    html = quote_html("<attribution><p>By <em>Someone</em></p></attribution>")
    expect(html).to include("<em>Someone</em>")
  end

  # NIST SP 800-53r5 sets an epigraph inside a tip.
  it "keeps a quote inside an admonition" do
    admonition = Metanorma::Document::Components::MultiParagraph::AdmonitionBlock
      .from_xml('<admonition type="tip"><quote><author>The Ware Report</author>' \
                "<p>A system design problem.</p></quote></admonition>")
    html = renderer.render_admonition(admonition)

    expect(html).to include("A system design problem.", "— The Ware Report")
  end

  it "renders quote children in document order, not grouped by kind" do
    quote = Metanorma::Document::Components::MultiParagraph::QuoteBlock
      .from_xml("<quote><p>First</p><ul><li><p>Second</p></li></ul>" \
                "<p>Third</p><ol><li><p>Fourth</p></li></ol></quote>")
    html = renderer.render_quote(quote)

    positions = %w[First Second Third Fourth].map { |text| html.index(text) }
    expect(positions).to all(be_a(Integer))
    expect(positions).to eq(positions.sort)
  end
end
