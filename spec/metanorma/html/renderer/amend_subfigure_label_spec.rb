# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

RSpec.describe "HTML renderer amendment subfigure captions" do
  let(:path) do
    File.expand_path("../../../fixtures/iso/amd/document-en.final.presentation.xml",
                     __dir__)
  end

  it "numbers the top-level figures without repeating their labels on subfigures" do
    xml = File.read(path).sub(/<newcontent><figure anchor="fig1"[^>]*>/) do |parent|
      parent + '<figure anchor="fig1a"><name>Sub one</name></figure>' \
               '<figure anchor="fig1b"><name>Sub two</name></figure>'
    end
    document = Metanorma::Iso::Document::Root.from_xml(xml)
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(document))

    expect(page.css(".AmendNewcontent figcaption").map { |caption| caption.text.strip })
      .to eq(["Sub one", "Sub two",
              "Figure A.1 — Conical (Boerner-type) divider",
              "Figure A.2 — Multiple-slot (riffle-type) divider with two collection boxes"])
  end
end
