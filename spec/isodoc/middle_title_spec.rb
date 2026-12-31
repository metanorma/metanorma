# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Presentation::XMLConvert do
  def convert(middle_title)
    described_class.new({}).convert("test", <<~XML, true)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <metanorma-extension><presentation-metadata>
          <middle-title>#{middle_title}</middle-title>
        </presentation-metadata></metanorma-extension>
        <sections><clause id="a"><title>Scope</title></clause></sections>
      </metanorma>
    XML
  end

  def titles(xml)
    Moxml.parse(xml).xpath("//*[local-name() = 'sections']/*[local-name() = 'p']")
      .map(&:text)
  end

  it "writes a middle title of several paragraphs, as ITU has" do
    expect(titles(convert("<p>Recommendation 1</p><p>The title</p>")))
      .to eq ["Recommendation 1", "The title"]
  end

  it "writes no middle title that has no text" do
    expect(titles(convert("<p/><p/>"))).to be_empty
    expect(titles(convert("<p/><p>&#xa0;</p>"))).to be_empty
  end
end
