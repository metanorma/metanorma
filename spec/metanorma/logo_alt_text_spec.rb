# frozen_string_literal: true

require "spec_helper"

RSpec.describe "organization logo alt text" do
  let(:converter) do
    conv = Metanorma::Standoc::Converter.new(:standoc, {})
    conv.init(document_attributes_node)
    conv
  end

  def logo_image(logo)
    xml = Metanorma::Utils.noko do |builder|
      converter.org_logo(builder, logo)
    end
    moxml_tree(xml).at("//logo/image")
  end

  it "parses the alt text of a quoted sponsor logo document attribute" do
    image = logo_image('images/adobe_logo.png["Adobe logo alt-text"]')

    expect(image["src"]).to eq("images/adobe_logo.png")
    expect(image["mimetype"]).to eq("image/png")
    expect(image["alt"]).to eq("Adobe logo alt-text")
  end

  it "parses an image: prefix and an unquoted alt text" do
    image = logo_image("image:images/adobe_logo.png[Adobe logo alt-text]")

    expect(image["src"]).to eq("images/adobe_logo.png")
    expect(image["alt"]).to eq("Adobe logo alt-text")
  end

  it "leaves a bare logo path without alt text unchanged" do
    image = logo_image("images/adobe_logo.png")

    expect(image["src"]).to eq("images/adobe_logo.png")
    expect(image["mimetype"]).to eq("image/png")
    expect(image["alt"]).to be_nil
  end

  it "parses the alt text of a cover-page image document attribute" do
    expect(converter.document_attribute_image_attrs('cover.png["Cover alt"]'))
      .to eq(src: "cover.png", alt: "Cover alt")
  end
end
