# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A figure's footnotes are defined in its key: the <dd> holds an
# <fmt-fn-body>. The definitions rendered empty, and the text only showed
# among the document's endnotes.
RSpec.describe "HTML renderer footnote defined in a figure key" do
  before do
    skip "metanorma-iso is not in this bundle: the flavour is consumer-declared" unless
      LegacySpecSandbox.flavour_in_bundle?("metanorma-iso")
  end

  def fn(id, source, number)
    "<fn id='#{id}' semx-id='#{source}' reference='1'>" \
      "<p>Body #{number}</p><fmt-fn-label><sup>(#{number})</sup></fmt-fn-label></fn>"
  end

  def definition(source, number)
    "<dt><p><fmt-fn-label><sup>(#{number})</sup></fmt-fn-label></p></dt>" \
      "<dd><fmt-fn-body id='body#{number}' target='#{source}' " \
      "reference='#{number}'>" \
      "<semx element='fn' source='#{source}'><p>Body #{number}</p></semx>" \
      "</fmt-fn-body></dd>"
  end

  let(:page) do
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Doc</title></bibdata>
        <sections><clause id="c1"><title>Clause</title>
          <figure id="f1">
            <figure id="f1a">
              <name>Direct name#{fn('fn1', 'src1', 11)}</name>
              <fmt-name><semx element='name' source='n1'>Sub#{fn('fn1', 'src1', 11)}</semx></fmt-name>
            </figure>
            #{fn('src2', 'src2', 12)}
            <key><name>Key</name><dl>#{definition('src1', 11)}#{definition('src2', 12)}</dl></key>
          </figure>
        </clause></sections>
      </metanorma>
    XML
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "shows each definition in the key" do
    definitions = page.css("#f1 dd").map { |dd| dd.text.strip }

    expect(definitions).to eq(["Body 11", "Body 12"])
  end

  it "prints each footnote text once" do
    expect(page.text.scan("Body 11").size).to eq(1)
    expect(page.text.scan("Body 12").size).to eq(1)
  end

  it "links the marker in the figure to its key definition" do
    marker = page.at_css("#f1a a.fn-link")
    href = marker["href"]

    expect(marker.text).to eq("11")
    expect(page.at_css("[id='#{href.delete_prefix('#')}']").text.strip)
      .to eq("Body 11")
  end
end
