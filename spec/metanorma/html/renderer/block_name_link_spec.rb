# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A cross-reference inside a block's name stays a link in its label.
RSpec.describe "HTML renderer links in block names" do
  def fmt_name(element)
    "<fmt-name id='_n'><span class='fmt-caption-label'>" \
      "<span class='fmt-element-name'>#{element}</span></span>" \
      "<span class='fmt-caption-delim'>: </span>" \
      "<semx element='name' source='_s'>Gauge block (see " \
      "<xref target='sec13' id='_x'/><semx element='xref' source='_x'>" \
      "<fmt-xref target='sec13'><span class='fmt-xref-label'>13.3</span>" \
      "</fmt-xref></semx>)</semx></fmt-name>"
  end

  def body
    "<p id='_p'>Body.</p>"
  end

  def render(klass, xml)
    renderer = Metanorma::Html::StandardRenderer.new
    Nokogiri::HTML.fragment(renderer.render(klass.from_xml(xml)))
  end

  def expect_link(html)
    link = html.at_css("a[href='#sec13']")
    expect(link&.text).to eq("13.3")
    expect(html.text.gsub(/[[:space:]]+/, " ")).to include("Gauge block (see 13.3)")
  end

  def blocks
    Metanorma::Document::Components
  end

  it "links from an example name" do
    html = render(blocks::AncillaryBlocks::ExampleBlock,
                  "<example id='e'>#{fmt_name('EXAMPLE')}#{body}</example>")
    expect_link(html.at_css(".example-label"))
  end

  it "links from the name of an example without paragraphs" do
    html = render(blocks::AncillaryBlocks::ExampleBlock,
                  "<example id='e'>#{fmt_name('EXAMPLE')}</example>")
    expect_link(html.at_css(".example-label"))
  end

  it "links a URL nested in a span of an example name" do
    name = "<fmt-name><span class='fmt-caption-label'>EXAMPLE " \
           "<fmt-link target='https://example.org'/></span></fmt-name>"
    html = render(blocks::AncillaryBlocks::ExampleBlock,
                  "<example id='e'>#{name}#{body}</example>")
    expect(html.at_css(".example-label a[href='https://example.org']"))
      .not_to be_nil
  end

  it "links from a term example name" do
    example = blocks::AncillaryBlocks::ExampleBlock.from_xml(
      "<termexample id='e'>#{fmt_name('EXAMPLE')}#{body}</termexample>",
    )
    renderer = Metanorma::Html::StandardRenderer.new
    html = Nokogiri::HTML.fragment(renderer.render_term_example(example))
    expect_link(html.at_css(".example-label"))
  end

  it "links from a figure name" do
    html = render(blocks::AncillaryBlocks::FigureBlock,
                  "<figure id='f'>#{fmt_name('Figure 1')}</figure>")
    expect_link(html.at_css("figcaption"))
  end

  it "links from a table name" do
    html = render(blocks::Tables::TableBlock,
                  "<table id='t'>#{fmt_name('Table 1')}" \
                  "<tbody><tr><td>x</td></tr></tbody></table>")
    expect_link(html.at_css(".table-caption"))
  end

  it "links from a formula name" do
    html = render(blocks::AncillaryBlocks::FormulaBlock,
                  "<formula id='m'>#{fmt_name('(1)')}</formula>")
    expect_link(html.at_css(".formula-number"))
  end

  it "links from a sourcecode name" do
    html = render(blocks::AncillaryBlocks::SourcecodeBlock,
                  "<sourcecode id='c'>#{fmt_name('Figure 2')}" \
                  "<body>x</body></sourcecode>")
    expect_link(html.at_css("figcaption"))
  end

  it "links from an admonition name" do
    html = render(blocks::MultiParagraph::AdmonitionBlock,
                  "<admonition id='a' type='note'>#{fmt_name('NOTE')}" \
                  "#{body}</admonition>")
    expect_link(html.at_css(".admonition-title"))
  end

  it "links from a requirement name" do
    html = render(blocks::Blocks::RequirementModel,
                  "<requirement id='r'>#{fmt_name('Requirement 1')}</requirement>")
    expect_link(html.at_css(".reqt-label"))
  end
end
