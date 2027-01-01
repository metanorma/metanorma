# frozen_string_literal: true

require_relative "../../spec_helper"
require "open3"

# The image adapter's Ractor contract: after the main Ractor seals, a
# worker Ractor may inspect, measure and manipulate images without loading
# gems or seeding globals itself. EMF parse/serialize stays a main-Ractor
# operation on eikogram-emf 0.2.x platform gems, so conversion is exercised
# in the main Ractor and the rest in the worker. Runs in a child process
# because sealing is process-global.
RSpec.describe "image service Ractor contract" do
  it "runs inspection and SVG operations in a worker Ractor after seal" do
    script = <<~'RUBY'
      require "tmpdir"
      require "metanorma"
      require "metanorma/standoc"
      require "metanorma/generic"

      Metanorma::Compile::RactorSeal.seal!

      main_conversion = Metanorma::Image.convert(
        "spec/assets/odf.emf", to: :svg
      ).content.include?("<svg")

      jpeg = ["ffd8ffc0000b08002000400101", "1100ffd9"].join
      Dir.mktmpdir do |dir|
        jpg = File.join(dir, "probe.jpg")
        File.binwrite(jpg, [jpeg].pack("H*"))

        worker = Ractor.new(jpg) do |jpeg_path|
          dimensions = Metanorma::Image.dimensions("spec/assets/rice_image1.png")
          fallback = Metanorma::Image.dimensions(jpeg_path)
          svg_dimensions = Metanorma::Image.dimensions("spec/assets/test.svg")
          uri = Metanorma::Image.datauri("rice_image1.png", "spec/assets")
          mime = Metanorma::Image.mime_type("spec/assets/rice_image1.png")
          suffixed = Metanorma::Image.suffix_ids(
            File.read("spec/assets/test.svg"), "doc1"
          )
          [
            dimensions.width, dimensions.height,
            fallback.width, fallback.height,
            svg_dimensions.width, svg_dimensions.height,
            uri.start_with?("data:image/png;base64,"),
            mime == "image/png",
            suffixed.include?('id="path1_doc1"'),
          ]
        end

        got = worker.value
        expected = [922, 776, 64, 32, 720, 960, true, true, true]
        raise got.inspect unless got == expected
      end
      raise "main conversion failed" unless main_conversion
      puts "RACTOR_IMAGE_OK"
    RUBY

    out, status = Open3.capture2e(RbConfig.ruby, "-e", script)
    expect(status.success?).to be(true), out
    expect(out).to include("RACTOR_IMAGE_OK")
  end
end
