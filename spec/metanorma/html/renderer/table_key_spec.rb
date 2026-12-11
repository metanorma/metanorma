# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A table legend (<key> with a definition list, as written for initials in
# a revision table) used to be dropped from the page, losing its text
# against the legacy output.
RSpec.describe "HTML renderer table key" do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata type="standard"><title language="en">Invented</title></bibdata>
        <sections>
          <clause id="c1" displayorder="1">
            <fmt-title depth="1">Revisions</fmt-title>
            <table id="t1">
              <tbody><tr><td>Changed text</td><td>AB</td></tr></tbody>
              <key><dl id="k1"><dt>AB</dt><dd><p>Ann Bee</p></dd></dl></key>
            </table>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Standoc::Document::Root.from_xml(xml),
      ),
    )
  end

  it "shows the key under the table" do
    key = page.at_css("#t1 tfoot")
    expect(key&.text.to_s).to include("Ann Bee")
    expect(key.css("dt").map(&:text)).to eq(["AB"])
  end
end
