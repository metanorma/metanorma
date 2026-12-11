# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# A formula can carry its own notes. The formula model did not map
# <note>, so the notes never reached the page.
RSpec.describe "HTML renderer formula with a note" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/is/document-en.presentation.xml",
                     __dir__)
  end
  let(:xml) do
    File.read(path).sub(
      %r{(<formula id="formulaA-1".*?)(</formula>)}m,
      "\\1<note id=\"formula-note-1\"><p id=\"formula-note-1-p\">" \
      "Invented note on the widget formula.</p></note>\\2",
    )
  end
  let(:page) do
    Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      ),
    )
  end

  it "renders the note inside the formula block" do
    formula = page.at_css("#formulaA-1")
    expect(formula.text).to include("Invented note on the widget formula.")
  end
end
