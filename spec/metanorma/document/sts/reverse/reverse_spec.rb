# frozen_string_literal: true

require "spec_helper"

# Memoizes the one STS parse/convert so the expensive sts-ruby class
# load is paid once for the whole spec file, not once per example.
module StsReverseSpecData
  SAMPLE_PATH = File.join(__dir__, "sample_sts.xml").freeze

  class << self
    def model
      @model ||= Metanorma::Document::Sts::Reverse.parse(
        File.read(SAMPLE_PATH),
      )
    end

    def result
      @result ||= Metanorma::Document::Sts::Reverse.convert(model)
    end

    def document
      @document ||= Nokogiri::XML(result).tap(&:remove_namespaces!)
    end
  end
end

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Document::Sts::Reverse do
  let(:result) { StsReverseSpecData.result }
  let(:document) { StsReverseSpecData.document }

  it "emits well-formed Metanorma XML" do
    expect(Nokogiri::XML(result).errors).to be_empty
  end

  it "emits a metanorma root and bibdata" do
    expect(result).to include("<metanorma", "<bibdata")
  end

  it "maps the title into bibdata" do
    expect(document.at_xpath("//bibdata/title").text)
      .to include("Widget Specification")
  end

  it "maps the identifier into bibdata" do
    expect(document.at_xpath("//bibdata/docidentifier").text)
      .to include("ISO 123")
  end

  it "maps the language into bibdata" do
    expect(document.at_xpath("//bibdata/language").text).to eq("en")
  end

  it "maps the publication date into bibdata" do
    expect(document.at_xpath("//bibdata/date").text).to eq("2024")
  end

  it "maps a section to a clause with its title" do
    expect(document.at_xpath("//sections/clause/title").text)
      .to include("Scope")
  end

  it "maps paragraph text" do
    expect(document.at_xpath("//sections/clause/p").text)
      .to include("This document covers widgets")
  end

  it "maps bold runs" do
    expect(document.at_xpath("//sections/clause/p/strong").text)
      .to eq("widgets")
  end

  it "maps xref targets" do
    xref = document.at_xpath("//sections/clause/p/xref")

    expect(xref.attributes["target"].value).to eq("sec_scope")
  end

  it "maps italic runs" do
    paragraph = document.xpath("//sections/clause/p")[1]

    expect(paragraph.at_xpath("em").text).to eq("emphasis")
  end

  it "maps monospace runs" do
    paragraph = document.xpath("//sections/clause/p")[1]

    expect(paragraph.at_xpath("tt").text).to eq("code")
  end

  it "maps the STS list to a ul" do
    items = document.xpath("//sections/clause/ul/li").map { |li| li.text.strip }

    expect(items).to include("First item", "Second item")
  end

  it "maps the table caption to a table name" do
    expect(document.at_xpath("//sections/clause/table/name").text)
      .to include("Widget parameters")
  end

  it "maps the table header cells" do
    cells = document.xpath("//sections/clause/table//th").map(&:text)

    expect(cells.map(&:strip)).to eq(["Parameter", "Value"])
  end

  it "maps the table body cells" do
    cells = document.xpath("//sections/clause/table//td").map(&:text)

    expect(cells.map(&:strip)).to eq(["Size", "Large"])
  end

  it "maps the ref-list to a bibliography section" do
    expect(document.at_xpath("//bibliography/references/bibitem"))
      .not_to be_nil
  end

  it "keeps the bibliography entry text" do
    expect(document.at_xpath("//bibliography").text)
      .to include("ISO 1, Widgets")
  end

  it "exposes the reverse direction through the Sts facade" do
    expect(Metanorma::Document::Sts.reverse(StsReverseSpecData.model))
      .to include("Widget Specification")
  end
end
