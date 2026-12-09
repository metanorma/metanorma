# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# Figures added by an amendment carry no numbered caption in the raw
# <newcontent>; the HTML renderer used to print the bare title and lose
# the "Figure A.1 — " label that the legacy isodoc output shows.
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

  it "prefixes the captions with the figure labels from the amend autonumber" do
    expect(captions(xml)).to eq(["Figure A.1 — #{first_title}",
                                 "Figure A.2 — #{second_title}"])
  end

  it "gives an unnumbered figure no number and does not count it" do
    source = xml.sub('<figure anchor="fig1"', '<figure unnumbered="true" anchor="fig1"')
    expect(captions(source)).to eq([first_title,
                                    "Figure A.1 — #{second_title}"])
  end

  it "letters consecutive figures of one subsequence under one number" do
    source = xml.gsub(/<figure anchor="(fig[12])"/,
                      '<figure subsequence="s" anchor="\1"')
    expect(captions(source)).to eq(["Figure A.1a — #{first_title}",
                                    "Figure A.1b — #{second_title}"])
  end

  it "counts alphabetic autonumbers along the alphabet" do
    source = xml.sub('<autonumber type="figure">A.1</autonumber>',
                     '<autonumber type="figure">A</autonumber>')
    expect(captions(source)).to eq(["Figure A — #{first_title}",
                                    "Figure B — #{second_title}"])
  end

  it "continues a lettered autonumber through a subsequence" do
    source = xml.sub('<autonumber type="figure">A.1</autonumber>',
                     '<autonumber type="figure">A.1b</autonumber>')
      .gsub(/<figure anchor="(fig[12])"/, '<figure subsequence="s" anchor="\1"')
    expect(captions(source)).to eq(["Figure A.1b — #{first_title}",
                                    "Figure A.1c — #{second_title}"])
  end

  it "counts a figure nested in a list before the figures after it" do
    source = xml.sub('<newcontent><figure anchor="fig1"',
                     '<newcontent><ul><li><figure anchor="figL"><name>Listed</name>' \
                     '</figure></li></ul><figure anchor="fig1"')
    expect(captions(source)).to eq(["Figure A.1 — Listed",
                                    "Figure A.2 — #{first_title}",
                                    "Figure A.3 — #{second_title}"])
  end
end
