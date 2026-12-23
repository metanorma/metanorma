# frozen_string_literal: true

require "tmpdir"
require "spec_helper"
require "metanorma/html"

RSpec.describe Metanorma::Html::ImageDimensions do
  def dims(bytes)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "image")
      File.binwrite(path, bytes)
      described_class.read(path)
    end
  end

  it "reads PNG dimensions from the IHDR chunk" do
    png = "\x89PNG\r\n\x1A\n".b + [13].pack("N") + "IHDR" +
      [1200, 800].pack("NN") + "\x08\x06\x00\x00\x00".b

    expect(dims(png)).to eq([1200, 800])
  end

  it "reads GIF dimensions from the screen descriptor" do
    expect(dims("GIF89a" + [320, 200].pack("vv"))).to eq([320, 200])
  end

  it "reads JPEG dimensions from the SOF marker" do
    jpeg = "\xFF\xD8\xFF\xC0\x00\x11\x08".b +
      [600, 900].pack("nn") + "\x03".b + ("\x00" * 9).b

    expect(dims(jpeg)).to eq([900, 600])
  end

  it "reads WebP lossless dimensions" do
    bits = (1024 - 1) | ((768 - 1) << 14)
    webp = "RIFF" + [0].pack("V") + "WEBP" + "VP8L" +
      [4].pack("V") + "\x2F".b + [bits].pack("V")

    expect(dims(webp)).to eq([1024, 768])
  end

  it "returns nil for unreadable data and missing files" do
    expect(dims("not an image")).to be_nil
    expect(described_class.read("/nonexistent/image.png")).to be_nil
  end
end
