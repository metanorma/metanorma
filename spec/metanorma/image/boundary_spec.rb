# frozen_string_literal: true

RSpec.describe "image processing boundary" do
  root = File.expand_path("../../..", __dir__)
  library = File.join(root, "lib")
  adapter = File.join(library, "metanorma", "image")

  def ruby_sources(root)
    Dir.glob(File.join(root, "{lib,spec}", "**", "*.rb"))
      .reject { |path| path.include?("/fixtures/") }
  end

  it "has no Vectory references in the library, specs or gemspec" do
    files = ruby_sources(root) + [File.join(root, "metanorma.gemspec")]
    files = files.reject { |path| File.expand_path(path) == __FILE__ }
    offenders = files.select { |path| File.read(path).match?(/vectory/i) }
    expect(offenders).to be_empty
  end

  it "reaches Claricle, Eikogram::Svg and image_size only through the image adapter" do
    files = Dir.glob(File.join(library, "**", "*.rb")).reject do |path|
      path == File.join(library, "metanorma", "image.rb") ||
        path.start_with?("#{adapter}/")
    end
    offenders = files.select do |path|
      File.read(path).match?(
        /^\s*require\s+["'](?:claricle|eikogram\/svg|image_size)["']/,
      )
    end
    expect(offenders).to be_empty
  end

  it "exposes the image service entry points from Metanorma::Image" do
    expect(Metanorma::Image).to respond_to(:datauri, :dimensions, :convert,
                                           :svgmap, :disambiguate_ids,
                                           :suffix_ids, :datauri_from_bytes)
  end
end
