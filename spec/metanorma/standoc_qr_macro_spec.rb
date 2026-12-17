require "spec_helper"

RSpec.describe Metanorma::Standoc do
  def convert_qr(body)
    input = "#{ASCIIDOC_BLANK_HDR}\n\n#{body}\n"
    Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS)).remove_namespaces!
  end

  def qr_image(body)
    convert_qr(body).at("//image")
  end

  def qr_svg(body)
    src = qr_image(body)["src"]
    src.delete_prefix("data:image/svg+xml;base64,").unpack1("m0")
  end

  it "renders a qr: target as an SVG image" do
    img = qr_image("qr:https://example.org/webcode/281936[]")
    expect(img["mimetype"]).to eq("image/svg+xml")
  end

  it "embeds the SVG in a base64 data URI" do
    img = qr_image("qr:https://example.org/webcode/281936[]")
    expect(img["src"]).to start_with("data:image/svg+xml;base64,")
  end

  it "generates an SVG document" do
    svg = qr_svg("qr:https://example.org/webcode/281936[]")
    expect(svg).to start_with("<svg").and include("viewBox=")
  end

  it "sets the alt text" do
    img = qr_image("qr:https://example.org/webcode/281936[]")
    expect(img["alt"]).to eq("QR code")
  end

  it "honours the width attribute for the image" do
    img = qr_image("qr:https://example.org/webcode/281936[width=22mm]")
    expect(img["width"]).to eq("22mm")
  end

  it "sizes the embedded SVG from the width attribute" do
    svg = qr_svg("qr:https://example.org/webcode/281936[width=22mm]")
    expect(svg).to include('width="22mm"')
  end
end
