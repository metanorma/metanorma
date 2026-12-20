# frozen_string_literal: true

require "nokogiri"
require "spec_helper"
require "metanorma/html/generator"

# postMN parity for the PDFA HTML output: all three transformations are
# produced natively by the document renderer instead of by postMN.py.
RSpec.describe "HTML renderer postMN parity" do
  let(:fixture) do
    File.expand_path(
      "../../../fixtures/iso/is/document-en.presentation.xml", __dir__
    )
  end

  describe "collapsible examples" do
    let(:html) do
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(File.read(fixture)),
        theme: Metanorma::Html::Theme.new(collapsible_examples: true),
      )
    end
    let(:page) { Nokogiri::HTML(html) }

    it "renders each example as details with a summary label" do
      expect(page.css("details.example").size).to be > 0
      expect(page.at_css("details.example > summary.example-label")).not_to be_nil
      expect(page.css("details.example details")).to be_empty
    end
  end

  describe "images" do
    let(:renderer) { Metanorma::Html::BaseRenderer.new }
    let(:image_class) { Metanorma::Document::Components::IdElements::Image }

    it "marks raster images lazy" do
      image = image_class.from_xml(
        '<image id="fig2" src="photo.jpg" height="300" width="400"/>',
      )
      html = renderer.render_image(image)
      expect(html).to include('loading="lazy"')
      expect(html).to include('height="300"')
      expect(html).to include('width="400"')
    end

    it "drops fixed dimensions on SVG image sources" do
      image = image_class.from_xml(
        '<image id="fig2" src="diagram.svg" height="300" width="400"/>',
      )
      html = renderer.render_image(image)
      expect(html).to include('loading="lazy"')
      expect(html).to include("diagram.svg")
      expect(html).not_to include('height="300"')
      expect(html).not_to include('width="400"')
    end

    it "cleans inline SVG sizing and style size rules" do
      image = image_class.from_xml(<<~XML)
        <image id="fig1" src="test.png" height="100" width="200" alt="Test">
          <svg xmlns="http://www.w3.org/2000/svg" width="100" height="50"
               preserveAspectRatio="xMidYMid" style="width: 100px; fill: red; height: 50px">
            <rect x="0" y="0" width="100" height="100" fill="red"/>
          </svg>
        </image>
      XML
      html = renderer.render_image(image)
      svg_tag = html[/<svg\b[^>]*>/]
      expect(svg_tag).not_to include("preserveAspectRatio")
      expect(svg_tag).not_to include('width="100"')
      expect(svg_tag).not_to include('height="50"')
      expect(svg_tag).to include("fill: red")
      expect(svg_tag).not_to include("width: 100px")
      expect(html).to include("<rect")
    end
  end

  describe "tables" do
    let(:html) do
      xml = File.read(fixture)
        .sub('<table id="table1"', '<table id="table1" class="sortable"')
      Metanorma::Html::Generator.generate(
        Metanorma::Iso::Document::Root.from_xml(xml),
      )
    end
    let(:page) { Nokogiri::HTML(html) }
    let(:table) { page.at_css("table#table1") }

    it "passes the source table class to the HTML table" do
      expect(table["class"].split).to include("table-block", "sortable")
    end

    it "wraps td/th content in a paragraph unless already a single paragraph" do
      cells = table.css("td, th").reject { |cell| cell.text.strip.empty? }
      expect(cells).not_to be_empty
      cells.each do |cell|
        if cell.xpath("./p").size == 1
          expect(cell.xpath("./p//p")).to be_empty
        else
          block_level = %w[div ul ol dl table figure pre section]
          block = cell.element_children.any? do |child|
            block_level.include?(child.name)
          end
          expect(block).to be(true),
                           "cell content is neither a paragraph nor a block: " \
                           "#{cell.inner_html[0, 120]}"
        end
      end
    end
  end
end
