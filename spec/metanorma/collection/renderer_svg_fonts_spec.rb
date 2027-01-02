# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Collection::Renderer do
  before do
    png = Base64.strict_encode64(File.binread("spec/assets/rice_image1.png"))
    File.write("raster.svg", <<~SVG)
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">
        <image width="1" height="1" href="data:image/png;base64,#{png}"/>
        <a href="mn://target"><text x="1" y="9">a</text></a>
      </svg>
    SVG
    xml = Asciidoctor.convert(<<~ADOC, *OPTIONS)
      = Images
      :docfile: member.adoc
      :nodoc:
      :novalid:
      :no-isobib:
      :docnumber: 1

      [[target]]
      == Clause

      [.svgmap]
      ====
      image::raster.svg[fonts=embedded]

      * <<target>>; mn://target
      ====

      [.svgmap]
      ====
      image::raster.svg[fonts=document]

      * <<target>>; mn://target
      ====
    ADOC
    File.write("member.xml", xml)
    File.write("collection.yml", <<~YAML)
      directives: [documents-inline]
      bibdata:
        type: collection
        title: { type: title-main, language: en, content: Images }
      manifest:
        level: collection
        title: Images
        docref:
          - fileref: member.xml
            identifier: Member
    YAML
    Metanorma::Collection.parse("collection.yml").render(
      format: %i[presentation xml], output_folder: File.expand_path("out"),
      compile: { install_fonts: false }
    )
  end

  def raster_svg_fonts(file)
    doc = Nokogiri::XML(File.read("out/#{file}"))
    images = doc.xpath("//d:figure/d:image[m:svg/m:image]",
                       "d" => doc.root.namespace.href,
                       "m" => "http://www.w3.org/2000/svg")
    images.map { |i| i["fonts"] }
  end

  it "keeps font choices for SVG maps with rasters", :aggregate_failures do
    expect(raster_svg_fonts("member.xml")).to eq(%w[embedded document])
    expect(raster_svg_fonts("member.presentation.xml"))
      .to eq(%w[embedded document])
  end
end
