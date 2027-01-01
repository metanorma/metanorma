# frozen_string_literal: true

require "base64"
require "moxml"
require "tempfile"
require "metanorma/image"

RSpec.describe Metanorma::Image do
  let(:png) { "spec/assets/rice_image1.png" }
  let(:svg) { "spec/assets/test.svg" }
  let(:emf) { "spec/assets/odf.emf" }
  let(:eps) { "spec/assets/img.eps" }

  describe ".dimensions" do
    it "reads PNG dimensions through Claricle inspection" do
      expect(described_class.dimensions(png).to_a).to eq [922, 776]
    end

    it "reads SVG dimensions from the root attributes" do
      expect(described_class.dimensions(svg).to_a).to eq [720, 960]
    end

    it "reads EMF dimensions through Claricle inspection" do
      expect(described_class.dimensions(emf).to_a).to eq [1275, 1275]
    end

    it "reads EPS dimensions from the bounding box" do
      expect(described_class.dimensions(eps).to_a).to eq [540, 720]
    end

    it "reads dimensions from image bytes" do
      expect(described_class.dimensions(File.binread(png)).to_a).to eq [922, 776]
    end

    it "falls back to image_size for a JPEG Claricle does not support" do
      jpeg = ["ffd8ffc0000b08002000400101", "1100ffd9"].join
      Tempfile.create(["probe", ".jpg"]) do |file|
        file.binmode
        file.write([jpeg].pack("H*"))
        file.flush
        expect(described_class.dimensions(file.path).to_a).to eq [64, 32]
      end
    end

    it "returns nil for an unreadable source" do
      expect(described_class.dimensions("not an image")).to be_nil
    end
  end

  describe ".inspection" do
    it "reports format, parse status and dimensions through Claricle" do
      info = described_class.inspection(png)
      expect(info.format).to eq "png"
      expect(info.parse_status).to eq "ok"
      expect([info.width, info.height]).to eq [922.0, 776.0]
    end
  end

  describe ".datauri" do
    it "encodes a path resolved against local_dir into a base64 data URI" do
      expect(described_class.datauri("rice_image1.png", "spec/assets"))
        .to eq("data:image/png;base64,#{Base64.strict_encode64(File.binread(png))}")
    end

    it "leaves data URIs and URLs unchanged" do
      uri = "data:image/png;base64,AAAA"
      expect(described_class.datauri(uri)).to eq uri
      expect(described_class.datauri("https://example.com/a.png"))
        .to eq "https://example.com/a.png"
    end

    it "recognises data URIs, URLs and absolute paths" do
      expect(described_class.datauri?("data:image/png;base64,AA")).to be true
      expect(described_class.url?("https://example.com/a.png")).to be true
      expect(described_class.absolute_path?("/tmp/a.png")).to be true
      expect(described_class.absolute_path?("a.png")).to be false
    end

    it "decodes a base64 data URI into its bytes and media type" do
      uri = "data:image/png;base64,#{Base64.strict_encode64(File.binread(png))}"
      decoded = described_class.decode_datauri(uri)
      expect(decoded[:mime]).to eq "image/png"
      expect(decoded[:bytes]).to eq File.binread(png)
      expect(described_class.decode_datauri("not a data uri")).to be_nil
    end

    it "resolves a relative path for a file read" do
      expect(described_class.svgmap_rewrite_path("rice_image1.png",
                                                 "spec/assets/"))
        .to eq "spec/assets/rice_image1.png"
    end

    it "reports the media type of files and data URIs" do
      expect(described_class.mime_type(png)).to eq "image/png"
      svg_bytes = '<svg xmlns="http://www.w3.org/2000/svg"/>'
      uri = "data:image/svg+xml;charset=utf-8;base64," \
            "#{Base64.strict_encode64(svg_bytes)}"
      expect(described_class.mime_type(uri)).to eq "image/svg+xml"
    end
  end

  describe "SVG helpers" do
    let(:svg_content) { File.read(svg) }

    it "disambiguates duplicate ids and references" do
      rewritten = described_class.disambiguate_ids(
        svg_content, "_inject_0", { "path1" => true }
      )
      expect(rewritten).to include('id="path1_inject_0"')
      expect(rewritten).not_to include('id="path1"')
    end

    it "suffixes every id in an SVG document" do
      rewritten = described_class.suffix_ids(svg_content, "doc1")
      expect(rewritten).to include('id="path1_doc1"')
      expect(rewritten).to include('id="svg1_doc1"')
    end

    it "encodes an inline SVG image node as a data URI" do
      doc = Moxml.new.parse(
        "<image><svg xmlns='http://www.w3.org/2000/svg' width='10' " \
        "height='20'><rect width='10' height='20'/></svg></image>",
      )
      uri = described_class.svg_datauri(doc.root)
      expect(uri).to start_with "data:image/svg+xml;base64,"
      decoded = Base64.strict_decode64(uri.split(",", 2).last)
      expect(decoded).to include("<svg")
      expect(decoded).to include('width="10"')
    end

    it "processes svgmap elements in a collection document" do
      doc = Moxml.new.parse(
        File.read("spec/fixtures/collection/rice-en.final.xml")
      )
      processed = described_class.svgmap(doc, "spec/fixtures/collection")
      expect(processed.to_xml).to include("svg1")
    end
  end

  describe ".convert" do
    it "converts EMF to SVG through Claricle" do
      conversion = described_class.convert(emf, to: :svg)
      expect(conversion.source_format).to eq "emf"
      expect(conversion.target_format).to eq "svg"
      expect(conversion.content).to include("<svg")
      expect(conversion.content).to include("1275.0000")
    end

    it "converts SVG to EMF through Claricle" do
      conversion = described_class.convert("spec/assets/odf.svg", to: :emf)
      expect(conversion.target_format).to eq "emf"
      expect(conversion.content.byteslice(0, 4).unpack1("V")).to eq 1
    end

    it "converts EPS to SVG through Claricle" do
      conversion = described_class.convert(eps, to: :svg)
      expect(conversion.content).to include("<svg")
    end

    it "converts EMF bytes given the explicit format" do
      conversion = described_class.convert(
        File.binread(emf), to: :svg, format: :emf
      )
      expect(conversion.content).to include("<svg")
    end

    it "encodes EMF files and converts the data URI to SVG" do
      datauri = described_class.emf_datauri(emf)
      expect(datauri).to start_with "data:image/emf;base64,"
      expect(described_class.emf_to_svg(datauri)).to include("<svg")
    end

    it "converts an EPS image node with inline text to SVG" do
      doc = Moxml.new.parse("<image>#{File.read(eps)}</image>")
      expect(described_class.eps_node_to_svg(doc.root)).to include("<svg")
    end

    it "converts an inline SVG image node to EMF bytes" do
      doc = Moxml.new.parse(
        "<image><svg xmlns='http://www.w3.org/2000/svg' width='10' " \
        "height='20'><rect width='10' height='20'/></svg></image>",
      )
      emf = described_class.svg_node_to_emf(doc.root)
      expect(emf.byteslice(0, 4).unpack1("V")).to eq 1
    end

    it "writes bytes to a temporary file and returns its path" do
      path = described_class.write_temp("<svg/>", "svg")
      expect(File.read(path)).to eq "<svg/>"
    end
  end
end
