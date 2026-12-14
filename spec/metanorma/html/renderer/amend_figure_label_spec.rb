# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Figures added by an amendment carry no numbered caption in the raw
# <newcontent>. The "Figure A.1 — " prefix follows isodoc's amend
# numbering: the figure's own number, the amend's autonumber for the first
# figure, and the previous number continued for the next ones.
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

  it "uses a figure's own number and continues it for the next figure" do
    expect(captions(xml))
      .to eq(["Figure A.1 — #{first_title}", "Figure A.2 — #{second_title}"])
  end

  it "starts from the autonumber when the first figure has no number" do
    source = xml.sub(' number="A.1" original-id="fig1"', ' original-id="fig1"')
    expect(captions(source))
      .to eq(["Figure A.1 — #{first_title}", "Figure A.2 — #{second_title}"])
  end

  it "leaves figures bare when the amend gives them no number" do
    source = xml.sub(' number="A.1" original-id="fig1"', ' original-id="fig1"')
      .sub('<autonumber type="figure">A.1</autonumber>', "")
    expect(captions(source)).to eq([first_title, second_title])
  end

  it "gives an unnumbered figure no prefix" do
    source = xml.sub('<figure anchor="fig1"', '<figure unnumbered="true" anchor="fig1"')
    expect(captions(source).first).to eq(first_title)
  end
end
