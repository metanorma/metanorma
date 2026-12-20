# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Document::Sts::Transformer::TableTransformer do
  let(:profile) do
    Metanorma::Document::Sts::Profile.new(
      name: :table_footnote_spec,
      reader_class: Metanorma::Iso::Document::Root,
    )
  end
  let(:input_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Table footnotes</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title>
            <table id="table1"><tbody><tr><td>Value<fn reference="a" id="fn1"><p>First table note.</p></fn></td></tr></tbody></table>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:sts_xml) { Metanorma::Document::Sts.convert(input_xml, profile: profile) }
  let(:html) { Metanorma::Document::Sts::HtmlRenderer.render(sts_xml, profile: profile.name) }

  before { Metanorma::Document::Sts::Profiles.register(profile) }
  after { Metanorma::Document::Sts::Profiles.delete(profile.name) }

  it "keeps the table footnote marker in the label, outside the paragraph" do
    expect(sts_xml).to match(%r{<fn id="fn1">\s*<label>a</label>\s*<p>First table note\.</p>\s*</fn>})
  end

  it "renders the label once in the table footer and once in the cell" do
    expect(html).to include('<sup class="fn-label">a</sup>',
                            '<div class="TableFootnote"><p>a First table note.</p></div>')
  end

  it "preserves parity with the labelled table footnote" do
    mn_html = "<table><tbody><tr><td>Value<sup>a</sup></td></tr></tbody>" \
              '<tfoot><tr><td><div class="TableFootnote"><p><sup>a</sup> First table note.</p></div></td></tr></tfoot></table>'
    report = Metanorma::Document::Sts::ParityValidator.validate(mn_html: mn_html, sts_html: html)

    expect(report.to_h).to include(pass: true)
  end

  it "renders only the body in the footer when the footnote has no label" do
    unlabelled_xml = sts_xml.sub("<label>a</label>", "")
    rendered_html = Metanorma::Document::Sts::HtmlRenderer.render(unlabelled_xml, profile: profile.name)

    expect(rendered_html).to include('<div class="TableFootnote"><p>First table note.</p></div>')
  end

  it "keeps a figure in a table cell as a fig, not flattened caption text" do
    fig_xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
          <title language="en" type="main">Cell figure</title>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="scope"><title>Scope</title>
            <table id="table2"><tbody><tr>
              <td><figure id="fig1" autonum="1"><fmt-name id="fn1"><span class="fmt-caption-label"><span class="fmt-element-name">Figure</span> <semx element="autonum" source="fig1">1</semx></span></fmt-name><fmt-xref-label><span class="fmt-element-name">Figure</span> <semx element="autonum" source="fig1">1</semx></fmt-xref-label><image id="img1" src="images/figure-u1.svg" mimetype="image/svg+xml"/></figure></td>
            </tr></tbody></table>
          </clause>
        </sections>
      </metanorma>
    XML
    fig_sts_xml = Metanorma::Document::Sts.convert(fig_xml, profile: profile)

    expect(fig_sts_xml).to match(%r{<td>\s*<fig[^>]*>.*?</fig>\s*</td>}m)
    expect(fig_sts_xml).to include("<label>Figure 1</label>")
    expect(fig_sts_xml.scan("Figure 1").size).to eq(1)
  end
end
