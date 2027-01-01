# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Requirements in a preface section" do
  %w[requirement recommendation permission].each do |type|
    it "prints a #{type} of the executive summary" do
      root = Metanorma::Standoc::Document::Root.from_xml(<<~XML)
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="standoc">
          <preface><executivesummary id="es"><p id="p">Lead-in</p>
            <#{type} id="r"><description><p id="d">Use two locks</p></description></#{type}>
          </executivesummary></preface>
        </metanorma>
      XML
      page = Nokogiri::HTML(Metanorma::Html::Generator.generate(root))

      expect(page.at_css("#es").text.split(/\s{2,}/).join(" "))
        .to match(/Lead-in.*Use two locks/m)
    end
  end
end
