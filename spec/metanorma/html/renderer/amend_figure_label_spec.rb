# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Figures added by an amendment carry no numbered caption in the raw
# <newcontent>. A "Figure A.1 — " prefix is printed only when its number is
# certain (the figure's own number, or the autonumber for a single figure);
# otherwise the bare title shows rather than a guessed number.
RSpec.describe "HTML renderer amendment figure caption" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/amd/document-en.final.presentation.xml",
                     __dir__)
  end
  let(:xml) { File.read(path) }
  let(:first_title) { "Conical (Boerner-type) divider" }
  let(:second_title) do
    "Multiple-slot (riffle-type) divider with two collection boxes"
  end

  def captions(source)
    page = Nokogiri::HTML(
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(source),
      ),
    )
    page.css(".AmendNewcontent figcaption").map { |c| c.text.strip }
  end

  it "uses a figure's own number and leaves a figure without one bare" do
    expect(captions(xml)).to eq(["Figure A.1 — #{first_title}", second_title])
  end

  it "does not guess a number for figures that carry none" do
    source = xml.sub(' number="A.1" original-id="fig1"', ' original-id="fig1"')
    expect(captions(source)).to eq([first_title, second_title])
  end

  it "takes the autonumber for a single figure without its own number" do
    source = xml.sub(' number="A.1" original-id="fig1"', ' original-id="fig1"')
      .sub(%r{<figure anchor="fig2".*?</figure>}m, "")
    expect(captions(source)).to eq(["Figure A.1 — #{first_title}"])
  end

  it "gives an unnumbered figure no prefix" do
    source = xml.sub('<figure anchor="fig1"', '<figure unnumbered="true" anchor="fig1"')
    expect(captions(source)).to eq([first_title, second_title])
  end
end
